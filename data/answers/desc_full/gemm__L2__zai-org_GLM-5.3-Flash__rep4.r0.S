# gemm(ni, nj, nk, alpha, beta, C, A, B)
# C = alpha*A*B + beta*C
# A: ni x nk, B: nk x nj, C: ni x nj, all row-major
# GNU assembler, AT&T syntax, x86-64 System V
# Uses AVX (256-bit), vector width 4 doubles, scalar tail for nj % 4.

    .text
    .globl  gemm
    .type   gemm, @function
    .p2align 4

# Register map (callee-saved):
#   rbp = remaining row count (ni)
#   rbx = nk
#   r12 = current row pointer of A
#   r13 = current row pointer of C
#   r14 = nj
#   r15 = base pointer of B
# Volatile: rax (byte offset in row), rdx (vector block counter),
#           rcx (k counter), rdi (B pointer), rsi (row bytes = nj*8)
# ymm8 = alpha, ymm9 = beta (broadcast), ymm0/ymm2/ymm3/ymm10 scratch

gemm:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbp              # rbp = ni (row loop counter)
    movq    %rsi, %r14              # r14 = nj
    shlq    $3, %rsi                # rsi = nj*8 (bytes per row of B/C)
    movq    %rdx, %rbx              # rbx = nk
    movq    %rcx, %r13              # r13 = C (current row pointer)
    movq    %r8,  %r12              # r12 = A (current row pointer)
    movq    %r9,  %r15              # r15 = B base

    vbroadcastsd %xmm0, %ymm8       # ymm8 = alpha
    vbroadcastsd %xmm1, %ymm9       # ymm9 = beta

.Lrow_loop:
    xorl    %eax, %eax              # rax = byte offset of current column j*8
    movq    %r14, %rdx
    shrq    $2, %rdx                # rdx = number of 4-wide (32-byte) blocks
    je      .Ltail

    # ---- vectorized j loop: blocks of 4 columns ----
.Lvec_loop:
    vxorpd  %ymm2, %ymm2, %ymm2     # acc = 0
    leaq    (%r15,%rax), %rdi       # rdi = &B[k=0][j]
    xorl    %ecx, %ecx              # k = 0
.Lkvec:
    cmpq    %rbx, %rcx
    jae     .Lkvec_done
    vbroadcastsd (%r12,%rcx,8), %ymm10   # a = A[i][k]
    vmulpd  (%rdi), %ymm10, %ymm0   # a * B[k][j..j+3]
    vaddpd  %ymm0, %ymm2, %ymm2     # acc += a * B[k][j..j+3]
    addq    %rsi, %rdi              # advance to B row k+1
    incq    %rcx
    jmp     .Lkvec
.Lkvec_done:
    vmulpd  %ymm8, %ymm2, %ymm2     # acc * alpha
    vmovupd (%r13,%rax), %ymm3      # load C[i][j..j+3]
    vmulpd  %ymm9, %ymm3, %ymm3     # * beta
    vaddpd  %ymm2, %ymm3, %ymm3     # + alpha*acc
    vmovupd %ymm3, (%r13,%rax)      # store back to C
    addq    $32, %rax
    decq    %rdx
    jne     .Lvec_loop

    # ---- scalar tail: remaining columns (nj % 4) ----
.Ltail:
    cmpq    %rsi, %rax
    jae     .Lrow_end
    leaq    (%r15,%rax), %rdi       # rdi = &B[k=0][j]
    vxorpd  %xmm2, %xmm2, %xmm2     # acc = 0
    xorl    %ecx, %ecx              # k = 0
.Lksca:
    cmpq    %rbx, %rcx
    jae     .Lksca_done
    vmovsd  (%r12,%rcx,8), %xmm3    # a = A[i][k]
    vmulsd  (%rdi), %xmm3, %xmm3    # a * B[k][j]
    vaddsd  %xmm3, %xmm2, %xmm2     # acc += a * B[k][j]
    addq    %rsi, %rdi              # advance to B row k+1
    incq    %rcx
    jmp     .Lksca
.Lksca_done:
    vmulsd  %xmm8, %xmm2, %xmm2     # acc * alpha
    vmovsd  (%r13,%rax), %xmm3      # load C[i][j]
    vmulsd  %xmm9, %xmm3, %xmm3     # * beta
    vaddsd  %xmm2, %xmm3, %xmm3     # + alpha*acc
    vmovsd  %xmm3, (%r13,%rax)      # store back to C
    addq    $8, %rax
    jmp     .Ltail

    # ---- advance to next row of C and A ----
.Lrow_end:
    leaq    (%r12,%rbx,8), %r12     # A row pointer += nk*8
    leaq    (%r13,%r14,8), %r13     # C row pointer += nj*8
    decq    %rbp
    jne     .Lrow_loop

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   gemm, .-gemm
