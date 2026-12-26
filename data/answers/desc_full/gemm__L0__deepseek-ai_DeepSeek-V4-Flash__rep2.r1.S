    .text
    .globl gemm
    .type gemm, @function

gemm:
    # System V calling convention:
    # rdi = ni, rsi = nj, rdx = nk
    # xmm0 = alpha, xmm1 = beta
    # rcx = C, r8 = A, r9 = B

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp
    subq    $24, %rsp

    # Save parameters
    movq    %rdi, %r12          # ni
    movq    %rsi, %r13          # nj
    movq    %rdx, %r14          # nk
    movq    %rcx, %rbp          # C
    movq    %r8, %r15           # A
    movq    %r9, %rbx           # B

    # Keep alpha/beta on stack
    movsd   %xmm0, 0(%rsp)
    movsd   %xmm1, 8(%rsp)

    # Compute row sizes
    movq    %r13, %rax
    shlq    $3, %rax            # nj * 8
    movq    %rax, 16(%rsp)      # row_bytes_C (not used, kept for clarity)

    # Loop over i (ni)
    xorq    %r10, %r10          # i = 0
.Li_loop:
    cmpq    %r12, %r10
    jge     .Ldone

    # Pointer to C row: C + i*nj
    movq    %r10, %rax
    imulq   %r13, %rax
    leaq    (%rbp, %rax, 8), %r11   # C_row

    # First: scale C row by beta
    movsd   8(%rsp), %xmm2     # beta
    pshufd  $0x44, %xmm2, %xmm2  # duplicate to all lanes

    movq    %r13, %rcx         # j counter
    testq   %rcx, %rcx
    je      .Lbeta_done

    # Check if beta is 1.0, skip scaling
    movsd   .Lone(%rip), %xmm3
    ucomisd %xmm3, %xmm2
    je      .Lbeta_done

    # Scaling loop (using 2 doubles at a time)
    movq    %r13, %rax
    shrq    %rax               # nj/2
    testq   %rax, %rax
    je      .Lbeta_scalar

.Lbeta_vec:
    movupd  (%r11), %xmm4
    mulpd   %xmm2, %xmm4
    movupd  %xmm4, (%r11)
    addq    $16, %r11
    decq    %rax
    jnz     .Lbeta_vec

    andq    $1, %rcx
    je      .Lbeta_done
    movsd   (%r11), %xmm4
    mulsd   %xmm2, %xmm4
    movsd   %xmm4, (%r11)
    jmp     .Lbeta_done

.Lbeta_scalar:
    # scalar loop
    xorq    %rax, %rax
.Lbeta_scalar_loop:
    movsd   (%r11), %xmm4
    mulsd   %xmm2, %xmm4
    movsd   %xmm4, (%r11)
    incq    %rax
    decq    %rcx
    jnz     .Lbeta_scalar_loop

.Lbeta_done:
    # Now compute alpha * A[i][k] * B[k][j] accumulation
    # Note: we have modified r11, reset for each k iteration
    movq    %r10, %rax
    imulq   %r14, %rax          # i*nk
    leaq    (%r15, %rax, 8), %rsi  # A_row = A + i*nk

    # Load alpha
    movsd   0(%rsp), %xmm5
    pshufd  $0x44, %xmm5, %xmm5  # broadcast

    # Loop over k (nk)
    xorq    %r8, %r8             # k = 0
.Lk_loop:
    cmpq    %r14, %r8
    jge     .Lnext_i

    # Load A[i][k]
    movsd   (%rsi, %r8, 8), %xmm6
    mulsd   %xmm5, %xmm6          # alpha * A[i][k]
    pshufd  $0x44, %xmm6, %xmm6   # broadcast

    # B[k] row: B + k*nj
    movq    %r8, %rax
    imulq   %r13, %rax
    leaq    (%rbx, %rax, 8), %rdi  # B_row

    # C row pointer (reset)
    movq    %r10, %rax
    imulq   %r13, %rax
    leaq    (%rbp, %rax, 8), %r11   # C_row

    # Inner loop over j using vector of 2
    movq    %r13, %rcx
    shrq    %rcx                  # nj/2
    testq   %rcx, %rcx
    je      .Lj_scalar

.Lj_vec:
    movupd  (%rdi), %xmm7
    mulpd   %xmm6, %xmm7
    addpd   (%r11), %xmm7
    movupd  %xmm7, (%r11)
    addq    $16, %rdi
    addq    $16, %r11
    decq    %rcx
    jnz     .Lj_vec

    movq    %r13, %rax
    andq    $1, %rax
    je      .Lnext_k
    # scalar last element
    movsd   (%rdi), %xmm7
    mulsd   %xmm6, %xmm7
    addsd   (%r11), %xmm7
    movsd   %xmm7, (%r11)

.Lj_scalar:
    # scalar loop if nj<2
    xorq    %rax, %rax
.Lj_scalar_loop:
    movsd   (%rdi), %xmm7
    mulsd   %xmm6, %xmm7
    addsd   (%r11), %xmm7
    movsd   %xmm7, (%r11)
    incq    %rax
    addq    $8, %rdi
    addq    $8, %r11
    cmpq    %r13, %rax
    jl      .Lj_scalar_loop

.Lnext_k:
    incq    %r8
    jmp     .Lk_loop

.Lnext_i:
    incq    %r10
    jmp     .Li_loop

.Ldone:
    addq    $24, %rsp
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
.size gemm, .-gemm

.section .rodata
.Lone:
    .double 1.0
