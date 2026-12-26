.text
.globl mm2
.type mm2, @function
mm2:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load stack arguments (B, C, D) into registers
    movq    56(%rsp), %r10      # B
    movq    64(%rsp), %r11      # C
    movq    72(%rsp), %r12      # D

    # Registers at this point:
    # %rdi = ni, %rsi = nj, %rdx = nk, %rcx = nl
    # %r8 = tmp, %r9 = A, %r10 = B, %r11 = C, %r12 = D
    # %xmm0 = alpha, %xmm1 = beta

    # Broadcast beta to ymm3 for vector scaling
    vbroadcastsd %xmm1, %ymm3

    # Phase 1: tmp = alpha * A * B
    movq    %rdi, %rbx          # rbx = ni (outer loop counter)
    testq   %rbx, %rbx
    jz      .phase1_done

.phase1_i_loop:
    # Row pointers for this i
    movq    %r8, %r13           # r13 = tmp_row_ptr
    movq    %r9, %r14           # r14 = A_row_ptr

    # Zero tmp row (length nj)
    movq    %rsi, %r9           # r9 = nj
    andq    $-4, %r9            # r9 = nj & -4 (vector length)
    vxorps  %ymm4, %ymm4, %ymm4 # zero vector
    xorq    %rax, %rax          # j = 0
.zero_vec:
    cmpq    %r9, %rax
    jge     .zero_scalar
    vmovupd %ymm4, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .zero_vec
.zero_scalar:
    cmpq    %rsi, %rax
    jge     .zero_done
    movq    $0, (%r13,%rax,8)
    incq    %rax
    jmp     .zero_scalar
.zero_done:

    # Loop over k (0 .. nk-1)
    xorq    %rbp, %rbp          # k = 0
    movq    %r10, %r15          # r15 = B_row_ptr (starts at B)
.phase1_k_loop:
    cmpq    %rdx, %rbp
    jge     .phase1_k_done

    # Load A[i][k], multiply by alpha, broadcast
    vmovsd  (%r14,%rbp,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vbroadcastsd %xmm2, %ymm2

    # Inner loop over j: tmp[i][j] += ymm2 * B[k][j]
    xorq    %rax, %rax
.phase1_j_vec:
    cmpq    %r9, %rax
    jge     .phase1_j_scalar
    vmovupd (%r15,%rax,8), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  (%r13,%rax,8), %ymm4, %ymm4
    vmovupd %ymm4, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .phase1_j_vec
.phase1_j_scalar:
    cmpq    %rsi, %rax
    jge     .phase1_j_done
    vmovsd  (%r15,%rax,8), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  (%r13,%rax,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r13,%rax,8)
    incq    %rax
    jmp     .phase1_j_scalar
.phase1_j_done:

    # Next k
    incq    %rbp
    leaq    (%r15,%rsi,8), %r15     # B_row_ptr += 8*nj
    jmp     .phase1_k_loop
.phase1_k_done:

    # Next i
    leaq    (%r13,%rsi,8), %r13     # tmp_row_ptr += 8*nj
    leaq    (%r14,%rdx,8), %r14     # A_row_ptr += 8*nk
    decq    %rbx
    jnz     .phase1_i_loop

.phase1_done:

    # Phase 2: D = beta * D + tmp * C
    movq    %rdi, %rbx          # rbx = ni again
    testq   %rbx, %rbx
    jz      .phase2_done

.phase2_i_loop:
    # Row pointers for this i
    movq    %r8, %r13           # r13 = tmp_row_ptr
    movq    %r12, %r14          # r14 = D_row_ptr

    # Scale D row by beta (length nl)
    movq    %rcx, %r9           # r9 = nl
    andq    $-4, %r9            # r9 = nl & -4
    xorq    %rax, %rax
.scale_vec:
    cmpq    %r9, %rax
    jge     .scale_scalar
    vmovupd (%r14,%rax,8), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rax,8)
    addq    $4, %rax
    jmp     .scale_vec
.scale_scalar:
    cmpq    %rcx, %rax
    jge     .scale_done
    vmovsd  (%r14,%rax,8), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    vmovsd  %xmm4, (%r14,%rax,8)
    incq    %rax
    jmp     .scale_scalar
.scale_done:

    # Loop over j (0 .. nj-1)
    xorq    %rbp, %rbp          # j = 0
    movq    %r11, %r15          # r15 = C_row_ptr (starts at C)
.phase2_j_loop:
    cmpq    %rsi, %rbp
    jge     .phase2_j_done

    # Load tmp[i][j], broadcast
    vmovsd  (%r13,%rbp,8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    # Inner loop over l: D[i][l] += tmp[i][j] * C[j][l]
    xorq    %rax, %rax
.phase2_l_vec:
    cmpq    %r9, %rax
    jge     .phase2_l_scalar
    vmovupd (%r15,%rax,8), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  (%r14,%rax,8), %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rax,8)
    addq    $4, %rax
    jmp     .phase2_l_vec
.phase2_l_scalar:
    cmpq    %rcx, %rax
    jge     .phase2_l_done
    vmovsd  (%r15,%rax,8), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  (%r14,%rax,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r14,%rax,8)
    incq    %rax
    jmp     .phase2_l_scalar
.phase2_l_done:

    # Next j
    incq    %rbp
    leaq    (%r15,%rcx,8), %r15     # C_row_ptr += 8*nl
    jmp     .phase2_j_loop
.phase2_j_done:

    # Next i
    leaq    (%r13,%rsi,8), %r13     # tmp_row_ptr += 8*nj
    leaq    (%r14,%rcx,8), %r14     # D_row_ptr += 8*nl
    decq    %rbx
    jnz     .phase2_i_loop

.phase2_done:

    # Epilogue
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
.size mm2, .-mm2
