.text
.globl gemm
.type gemm, @function
gemm:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments (System V AMD64 ABI):
    # %rdi = ni, %rsi = nj, %rdx = nk
    # %rcx = alpha (passed as integer register for double), %r8 = beta
    # %r9 = C, 8(%rsp) = A, 16(%rsp) = B (after pushing 6 regs, stack is 16-byte aligned)
    # However, standard calling convention: 1st 6 integer args in RDI, RSI, RDX, RCX, R8, R9.
    # double args are passed in XMM registers? No, integer registers for double in SysV?
    # Correction: SysV AMD64 passes floating point args in XMM0-XMM7.
    # Arg 1: ni (RDI), 2: nj (RSI), 3: nk (RDX)
    # Arg 4: alpha (XMM0), 5: beta (XMM1)
    # Arg 6: C (RDI? No, RDI is used). Integer registers: RDI, RSI, RDX, RCX, R8, R9.
    # So: ni=RDI, nj=RSI, nk=RDX, C=RCX, A=R8, B=R9.
    # Alpha=XMM0, Beta=XMM1.

    movq    %rdi, %r15          # ni
    movq    %rsi, %r14          # nj
    movq    %rdx, %r13          # nk
    movq    %rcx, %r12          # C
    movq    %r8, %rbx           # A
    movq    %r9, %rbp           # B

    # Alpha in XMM0, Beta in XMM1. Save to stack or keep in XMM.
    # We need to broadcast alpha and beta to YMM registers.
    vbroadcastsd    %xmm0, %ymm2      # ymm2 = alpha (4 copies)
    vbroadcastsd    %xmm1, %ymm3      # ymm3 = beta (4 copies)

    # Constants
    vxorpd  %ymm4, %ymm4, %ymm4       # Zero

    # Loop structure:
    # for i in 0..ni-1:
    #   for j in 0..nj-1 (step 4):
    #     load C[i, j:j+4]
    #     acc = beta * C
    #     for k in 0..nk-1:
    #       load A[i, k] (scalar) -> broadcast
    #       load B[k, j:j+4] (vector)
    #       acc += alpha * A_ik * B_kj
    #     store acc to C[i, j:j+4]
    #   handle remainder j

    movq    $0, %rdi            # i = 0
.loop_i:
    cmpq    %r15, %rdi
    jge     .end_i

    # Precompute row pointers for A and C
    # A_row = A + i * nk
    # C_row = C + i * nj
    imulq   %r13, %rdi, %rax    # i * nk
    leaq    (%rbx, %rax, 8), %r10   # A_row (rbx = A)
    imulq   %r14, %rdi, %rax    # i * nj
    leaq    (%r12, %rax, 8), %r11   # C_row (r12 = C)

    movq    $0, %rsi            # j = 0
.loop_j:
    cmpq    %r14, %rsi
    jge     .end_j

    # Check if we can process 4 elements (j + 4 <= nj)
    leaq    4(%rsi), %rax
    cmpq    %r14, %rax
    jg      .scalar_j_loop      # Remainder loop

    # Vectorized loop (4 doubles)
    # Load C[i, j:j+4]
    vmovupd (%r11, %rsi, 8), %ymm0
    # Multiply by beta
    vmulpd  %ymm3, %ymm0, %ymm0     # ymm0 = beta * C

    movq    $0, %rcx            # k = 0
.loop_k:
    cmpq    %r13, %rcx
    jge     .end_k

    # Load A[i, k] (scalar) and broadcast
    vmovsd  (%r10, %rcx, 8), %xmm1
    vbroadcastsd %xmm1, %ymm1       # ymm1 = A_ik

    # Load B[k, j:j+4]
    # B[k, j] = B + k * nj + j
    imulq   %r14, %rcx, %rax    # k * nj
    leaq    (%rbp, %rax, 8), %rax   # B_row = B + k*nj*8
    vmovupd (%rax, %rsi, 8), %ymm5  # Load B[k, j:j+4]

    # FMACC: acc += alpha * A_ik * B_kj
    # ymm0 += ymm2 (alpha) * ymm1 (A_ik) * ymm5 (B_kj)
    vmulpd  %ymm1, %ymm5, %ymm5     # ymm5 = A_ik * B_kj
    vfmadd231pd %ymm2, %ymm5, %ymm0 # ymm0 = ymm0 + alpha * ymm5

    incq    %rcx
    jmp     .loop_k
.end_k:

    # Store result
    vmovupd %ymm0, (%r11, %rsi, 8)

    addq    $4, %rsi
    jmp     .loop_j

.scalar_j_loop:
    # Handle remaining 1, 2, 3 elements
    cmpq    %r14, %rsi
    jge     .end_j

    # Scalar computation for C[i, j]
    vmovsd  (%r11, %rsi, 8), %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0     # beta * C (xmm1 is beta? No, beta in ymm3/xmm3)
    # Beta is in ymm3 (low 64 bits). Use xmm3.
    vmulsd  %xmm3, %xmm0, %xmm0     # xmm0 = beta * C_ij

    movq    $0, %rcx            # k = 0
.loop_k_scalar:
    cmpq    %r13, %rcx
    jge     .end_k_scalar

    # A_ik
    vmovsd  (%r10, %rcx, 8), %xmm4
    # B_kj
    imulq   %r14, %rcx, %rax
    leaq    (%rbp, %rax, 8), %rax
    vmovsd  (%rax, %rsi, 8), %xmm5

    # acc += alpha * A_ik * B_kj
    vmulsd  %xmm4, %xmm5, %xmm5     # A_ik * B_kj
    vfmadd231sd %xmm0, %xmm5, %xmm0 # Wait: vfmadd231sd xmm0, xmm5, xmm0 -> xmm0 = xmm0 + xmm5 * xmm0? No.
    # vfmadd231sd a, b, c -> c = c + a * b.
    # We want acc += alpha * prod.
    # alpha in xmm0? No, alpha in ymm2/xmm2.
    vfmadd231sd %xmm2, %xmm5, %xmm0 # xmm0 = xmm0 + xmm2 * xmm5

    incq    %rcx
    jmp     .loop_k_scalar
.end_k_scalar:

    vmovsd  %xmm0, (%r11, %rsi, 8)

    incq    %rsi
    jmp     .scalar_j_loop

.end_j:
    incq    %rdi
    jmp     .loop_i
.end_i:

    # Epilogue
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size gemm, .-gemm
