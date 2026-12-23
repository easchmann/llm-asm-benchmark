    .text
    .globl mm2
    .type mm2, @function

mm2:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq    $8, %rsp            # align stack to 16 bytes (6 pushes = 48, +8 = 56, need 8 → alignment)

    movq    %rdi, %r12          # ni
    movq    %rsi, %r13          # nj
    movq    %rdx, %r14          # nk
    movq    %rcx, %r15          # nl
    movq    %r8, %r8            # tmp
    movq    %r9, %r9            # A
    movq    8(%rsp), %r10       # B (after alignment, first stack arg is at rsp+8)
    movq    16(%rsp), %r11      # C
    movq    24(%rsp), %rdx      # D

    # Phase 1: Zero tmp (ni*nj doubles)
    movq    %r12, %rax
    imulq   %r13, %rax          # total = ni*nj
    movq    %rax, %rcx
    movq    %r8, %rdi           # ptr = tmp
    vxorpd  %ymm0, %ymm0, %ymm0 # zero vector
    xorq    %rsi, %rsi          # counter

.zero_loop_vec:
    cmp     $4, %rcx
    jl      .zero_loop_scalar
    vmovupd %ymm0, (%rdi)
    addq    $32, %rdi
    subq    $4, %rcx
    jmp     .zero_loop_vec

.zero_loop_scalar:
    testq   %rcx, %rcx
    jz      .zero_done
    movq    $0, (%rdi)
    addq    $8, %rdi
    decq    %rcx
    jmp     .zero_loop_scalar

.zero_done:

    # Phase 2: tmp = alpha*A*B
    # for i in 0..ni-1
    xorq    %rbx, %rbx          # i = 0
.outer_i:
    cmpq    %r12, %rbx
    jge     .phase2_done

    # for k in 0..nk-1
    xorq    %rbp, %rbp          # k = 0
.inner_k:
    cmpq    %r14, %rbp
    jge     .outer_i_end

    # a_ik = alpha * A[i][k]
    movq    %rbx, %rax
    imulq   %r14, %rax
    addq    %rbp, %rax
    vmovsd  (%r9,%rax,8), %xmm2 # load A[i][k]
    vmulsd  %xmm0, %xmm2, %xmm2 # alpha * A[i][k]

    # broadcast to ymm
    vbroadcastsd %xmm2, %ymm2

    # compute pointers for this (i,k)
    # tmp row = tmp + i*nj*8
    movq    %rbx, %rax
    imulq   %r13, %rax
    leaq    (%r8,%rax,8), %rsi  # ptr_tmp = tmp + i*nj*8
    # B row = B + k*nj*8
    movq    %rbp, %rax
    imulq   %r13, %rax
    leaq    (%r10,%rax,8), %rdi # ptr_B = B + k*nj*8

    # j loop vectorized
    xorq    %rcx, %rcx          # j = 0
.vector_j_loop:
    addq    $4, %rcx
    cmpq    %r13, %rcx
    jg      .vector_j_done

    vmovupd -4(%rdi,%rcx,8), %ymm3   # load B[k][j..j+3]
    vmovupd -4(%rsi,%rcx,8), %ymm4   # load tmp[i][j..j+3]
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, -4(%rsi,%rcx,8)
    jmp     .vector_j_loop

.vector_j_done:
    subq    $4, %rcx            # undo last increment
    # scalar remainder
.scalar_j_loop:
    cmpq    %r13, %rcx
    jge     .scalar_j_done
    movq    %rcx, %rax
    vmovsd  (%rdi,%rax,8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vmovsd  (%rsi,%rax,8), %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%rsi,%rax,8)
    incq    %rcx
    jmp     .scalar_j_loop

.scalar_j_done:
    incq    %rbp
    jmp     .inner_k

.outer_i_end:
    incq    %rbx
    jmp     .outer_i

.phase2_done:

    # Phase 3: D = beta * D
    # for i in 0..ni-1, for l in 0..nl-1 vectorized by 4
    xorq    %rbx, %rbx          # i = 0
.scale_i_loop:
    cmpq    %r12, %rbx
    jge     .scale_done

    movq    %rbx, %rax
    imulq   %r15, %rax
    leaq    (%rdx,%rax,8), %rsi # ptr_D = D + i*nl*8

    xorq    %rcx, %rcx          # l = 0
.scale_l_vec:
    addq    $4, %rcx
    cmpq    %r15, %rcx
    jg      .scale_l_vec_done
    vmovupd -4(%rsi,%rcx,8), %ymm3
    vmulpd  %ymm1, %ymm3, %ymm3
    vmovupd %ymm3, -4(%rsi,%rcx,8)
    jmp     .scale_l_vec

.scale_l_vec_done:
    subq    $4, %rcx
.scale_l_scalar:
    cmpq    %r15, %rcx
    jge     .scale_l_scalar_done
    movq    %rcx, %rax
    vmovsd  (%rsi,%rax,8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vmovsd  %xmm3, (%rsi,%rax,8)
    incq    %rcx
    jmp     .scale_l_scalar

.scale_l_scalar_done:
    incq    %rbx
    jmp     .scale_i_loop

.scale_done:

    # Phase 4: D += tmp*C
    # for i in 0..ni-1
    xorq    %rbx, %rbx          # i = 0
.dgemm_i_loop:
    cmpq    %r12, %rbx
    jge     .done

    # tmp_row = tmp + i*nj*8
    movq    %rbx, %rax
    imulq   %r13, %rax
    leaq    (%r8,%rax,8), %rsi  # ptr_tmp_row

    # D_row = D + i*nl*8
    movq    %rbx, %rax
    imulq   %r15, %rax
    leaq    (%rdx,%rax,8), %rdi # ptr_D_row

    # for j in 0..nj-1
    xorq    %rbp, %rbp          # j = 0
.dgemm_j_loop:
    cmpq    %r13, %rbp
    jge     .dgemm_i_end

    # tmp_ij = tmp[i][j]
    vmovsd  (%rsi,%rbp,8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    # C_row = C + j*nl*8
    movq    %rbp, %rax
    imulq   %r15, %rax
    leaq    (%r11,%rax,8), %rcx # ptr_C_row

    # vectorized l loop
    xorq    %r9, %r9            # l = 0
.dgemm_l_vec:
    addq    $4, %r9
    cmpq    %r15, %r9
    jg      .dgemm_l_vec_done
    vmovupd -4(%rcx,%r9,8), %ymm3   # C[j][l..l+3]
    vmovupd -4(%rdi,%r9,8), %ymm4   # D[i][l..l+3]
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, -4(%rdi,%r9,8)
    jmp     .dgemm_l_vec

.dgemm_l_vec_done:
    subq    $4, %r9
.dgemm_l_scalar:
    cmpq    %r15, %r9
    jge     .dgemm_l_scalar_done
    vmovsd  (%rcx,%r9,8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vmovsd  (%rdi,%r9,8), %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%rdi,%r9,8)
    incq    %r9
    jmp     .dgemm_l_scalar

.dgemm_l_scalar_done:
    incq    %rbp
    jmp     .dgemm_j_loop

.dgemm_i_end:
    incq    %rbx
    jmp     .dgemm_i_loop

.done:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
