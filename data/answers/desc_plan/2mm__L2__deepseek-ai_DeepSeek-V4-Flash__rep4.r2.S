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
    subq    $8, %rsp

    movq    %rdi, %r12          # ni
    movq    %rsi, %r13          # nj
    movq    %rdx, %r14          # nk
    movq    %rcx, %r15          # nl
    movq    %r8, %r8            # tmp
    movq    %r9, %r9            # A

    # After 6 pushes (48 bytes) + sub 8 = 56 bytes of stack used
    # So original stack arguments are now at:
    #   B: 56(%rsp) = 64+? Actually before pushing, args were at 8(%rsp) for B, 16(%rsp) for C, 24(%rsp) for D.
    # After push/push etc, they’ve moved down by 56 bytes.
    # Wait, careful: we pushed 6 regs = 48 bytes, then sub $8 = 56 total.
    # Original rsp had return address at 0(%rsp). At entry, B was at 8(%rsp).
    # After 6 pushes: each push decrements rsp by 8. After 6 pushes, rsp points to original -48.
    # Then sub $8 → original -56. So:
    #   B: 8+56 = 64(%rsp)
    #   C: 16+56 = 72(%rsp)
    #   D: 24+56 = 80(%rsp)

    movq    64(%rsp), %r10      # B
    movq    72(%rsp), %r11      # C
    movq    80(%rsp), %rdx      # D

    # Phase 1: Zero tmp (ni*nj doubles)
    movq    %r12, %rax
    imulq   %r13, %rax
    movq    %rax, %rcx
    movq    %r8, %rdi
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rsi, %rsi

.zero_loop_vec:
    cmpq    $4, %rcx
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
    xorq    %rbx, %rbx          # i = 0
.outer_i:
    cmpq    %r12, %rbx
    jge     .phase2_done

    xorq    %rbp, %rbp          # k = 0
.inner_k:
    cmpq    %r14, %rbp
    jge     .outer_i_end

    # a_ik = alpha * A[i][k]
    movq    %rbx, %rax
    imulq   %r14, %rax
    addq    %rbp, %rax
    vmovsd  (%r9,%rax,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2

    vbroadcastsd %xmm2, %ymm2

    # tmp row
    movq    %rbx, %rax
    imulq   %r13, %rax
    leaq    (%r8,%rax,8), %rsi

    # B row
    movq    %rbp, %rax
    imulq   %r13, %rax
    leaq    (%r10,%rax,8), %rdi

    # j loop vectorized
    xorq    %rcx, %rcx          # j = 0
.vector_j_loop:
    cmpq    %r13, %rcx
    jge     .vector_j_done
    # check if at least 4 left
    movq    %r13, %rax
    subq    %rcx, %rax
    cmpq    $4, %rax
    jl      .scalar_j_loop

    vmovupd (%rdi,%rcx,8), %ymm3
    vmovupd (%rsi,%rcx,8), %ymm4
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rsi,%rcx,8)
    addq    $4, %rcx
    jmp     .vector_j_loop

.vector_j_done:
    jmp     .scalar_j_done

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

    # Phase 3: D = beta * D (vectorized)
    xorq    %rbx, %rbx          # i = 0
.scale_i_loop:
    cmpq    %r12, %rbx
    jge     .scale_done

    movq    %rbx, %rax
    imulq   %r15, %rax
    leaq    (%rdx,%rax,8), %rsi

    xorq    %rcx, %rcx          # l = 0
.scale_l_vec:
    cmpq    %r15, %rcx
    jge     .scale_l_vec_done
    movq    %r15, %rax
    subq    %rcx, %rax
    cmpq    $4, %rax
    jl      .scale_l_scalar

    vmovupd (%rsi,%rcx,8), %ymm3
    vmulpd  %ymm1, %ymm3, %ymm3
    vmovupd %ymm3, (%rsi,%rcx,8)
    addq    $4, %rcx
    jmp     .scale_l_vec

.scale_l_vec_done:
    jmp     .scale_l_scalar_done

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
    xorq    %rbx, %rbx          # i = 0
.dgemm_i_loop:
    cmpq    %r12, %rbx
    jge     .done

    # tmp_row
    movq    %rbx, %rax
    imulq   %r13, %rax
    leaq    (%r8,%rax,8), %rsi

    # D_row
    movq    %rbx, %rax
    imulq   %r15, %rax
    leaq    (%rdx,%rax,8), %rdi

    xorq    %rbp, %rbp          # j = 0
.dgemm_j_loop:
    cmpq    %r13, %rbp
    jge     .dgemm_i_end

    vmovsd  (%rsi,%rbp,8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    # C_row
    movq    %rbp, %rax
    imulq   %r15, %rax
    leaq    (%r11,%rax,8), %rcx

    xorq    %r9, %r9            # l = 0
.dgemm_l_vec:
    cmpq    %r15, %r9
    jge     .dgemm_l_vec_done
    movq    %r15, %rax
    subq    %r9, %rax
    cmpq    $4, %rax
    jl      .dgemm_l_scalar

    vmovupd (%rcx,%r9,8), %ymm3
    vmovupd (%rdi,%r9,8), %ymm4
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rdi,%r9,8)
    addq    $4, %r9
    jmp     .dgemm_l_vec

.dgemm_l_vec_done:
    jmp     .dgemm_l_scalar_done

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
