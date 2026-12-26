# trmv: y = L * x  (lower-triangular matrix-vector multiply)
# void trmv(long n, const double *L, const double *x, double *y)
# RDI = n, RSI = L, RDX = x, RCX = y
# System V AMD64 calling convention.
# Requires SSE2, AVX2 (no AVX-512).

    .text
    .globl trmv
    .type trmv, @function

trmv:
    push    %rbp
    movq    %rsp, %rbp

    # Save registers that we use (callee-saved)
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    movq    %rdi, %r8          # r8 = n
    movq    %rsi, %r9          # r9 = L pointer
    movq    %rdx, %r10         # r10 = x pointer
    movq    %rcx, %r11         # r11 = y pointer

    # Test if n >= 4 for vectorization
    cmpq    $4, %r8
    jl      .Lscalar_loop      # if n < 4, do scalar

    # Align stack to 32-byte boundary for ymm loads (though not strictly necessary)
    movq    %rsp, %r15
    andq    $-32, %rsp
    subq    $32, %rsp          # room for 2 ymm values (for saving)

    # Vectorized loop over i = 0..n-1 (process 4 rows per iteration)
    xorq    %r12, %r12         # r12 = i (row index)
    movq    %r8, %r13
    subq    $4, %r13
    jl      .Lvec_done

.Lvec_outer:
    # For rows i, i+1, i+2, i+3: compute y[i..i+3]
    # Each row: sum_{j=0..i} L[i*n + j] * x[j]
    # We will process first 4 columns together, then handle remainder scalar.

    # --- Zero accumulators for the four rows ---
    vxorpd  %ymm0, %ymm0, %ymm0   # y0_acc = 0 (row i)
    vxorpd  %ymm1, %ymm1, %ymm1   # y1_acc = 0 (row i+1)
    vxorpd  %ymm2, %ymm2, %ymm2   # y2_acc = 0 (row i+2)
    vxorpd  %ymm3, %ymm3, %ymm3   # y3_acc = 0 (row i+3)

    # --- Process j = 0..3 in vectorized manner (4 columns at a time) ---
    xorq    %r14, %r14           # j = 0

    # Ensure we have at least 4 columns for vectorization
    cmpq    $4, %r8
    jl      .Lvec_next_j_scalar    # not enough columns -> scalar j

.Lvec_j_loop:
    # Vector load from L for the four rows, column j..j+3
    # Row i:      base = L + (i)*n + j
    # Row i+1:    base = L + (i+1)*n + j
    # Row i+2:    base = L + (i+2)*n + j
    # Row i+3:    base = L + (i+3)*n + j

    movq    %r9, %rax            # L base
    imulq   %r8, %r13            # (n * (i+3)) -- but we need per-row offsets
    # Better: compute row pointer offsets
    movq    %r12, %rbx           # i
    imulq   %r8, %rbx            # i*n
    addq    %r14, %rbx           # + j
    leaq    (%r9,%rbx,8), %rax   # L + (i*n + j)*8

    # Load x[j..j+3]
    vmovupd (%r10,%r14,8), %ymm4

    # Load L for row i
    vmovupd (%rax), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0

    # Row i+1: If i+1 <= (n-1) and j <= i+1
    leaq    (%r9,%rbx,8), %rax
    addq    %r8, %rbx            # + n
    leaq    (%r9,%rbx,8), %rax   # L + ((i+1)*n + j)*8
    vmovupd (%rax), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1

    # Row i+2
    addq    %r8, %rbx            # + n => (i+2)*n
    leaq    (%r9,%rbx,8), %rax
    vmovupd (%rax), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    # Row i+3
    addq    %r8, %rbx            # + n => (i+3)*n
    leaq    (%r9,%rbx,8), %rax
    vmovupd (%rax), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3

    # Advance j by 4
    addq    $4, %r14
    cmpq    %r8, %r14
    jl      .Lvec_j_loop

.Lvec_next_j_scalar:
    # Handle remaining columns j from current r14 to min(i+3, n-1)
    # Since we already vectorized 4 at a time, usually remainder 0..3
    movq    %r12, %rbx          # i
    imulq   %r8, %rbx           # i*n
    addq    %r14, %rbx          # + j

    # Loop over remaining j
.Lvec_j_scalar:
    cmpq    %r8, %r14
    jge     .Lvec_after_j

    # Load x[j]
    vmovsd  (%r10,%r14,8), %xmm4

    # Row i
    movq    %rbx, %rax
    leaq    (%r9,%rax,8), %rax
    vmovsd  (%rax), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0

    # Row i+1 if j <= i+1
    cmpq    %r12, %r14
    jg      .Lvec_no_row1
    # i+1 row
    movq    %rbx, %rax
    addq    %r8, %rax
    leaq    (%r9,%rax,8), %rax
    vmovsd  (%rax), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1
.Lvec_no_row1:

    # Row i+2 if j <= i+2
    leaq    1(%r12), %rax      # i+1
    cmpq    %rax, %r14
    jg      .Lvec_no_row2
    movq    %rbx, %rax
    addq    %r8, %rax          # (i+1)*n
    addq    %r8, %rax          # (i+2)*n
    leaq    (%r9,%rax,8), %rax
    vmovsd  (%rax), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2
.Lvec_no_row2:

    # Row i+3 if j <= i+3
    leaq    2(%r12), %rax      # i+2
    cmpq    %rax, %r14
    jg      .Lvec_no_row3
    movq    %rbx, %rax
    addq    %r8, %rax
    addq    %r8, %rax
    addq    %r8, %rax          # (i+3)*n
    leaq    (%r9,%rax,8), %rax
    vmovsd  (%rax), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3
.Lvec_no_row3:

    incq    %r14
    incq    %rbx
    jmp     .Lvec_j_scalar

.Lvec_after_j:
    # Store results to y[i..i+3]
    # Only store if index < n
    movq    %r11, %rax          # y base

    # Row i
    vmovsd  %xmm0, (%rax,%r12,8)
    # Row i+1
    leaq    1(%r12), %rcx
    cmpq    %r8, %rcx
    jge     .Lvec_skip_store1
    vmovsd  %xmm1, (%rax,%rcx,8)
.Lvec_skip_store1:
    # Row i+2
    leaq    2(%r12), %rcx
    cmpq    %r8, %rcx
    jge     .Lvec_skip_store2
    vmovsd  %xmm2, (%rax,%rcx,8)
.Lvec_skip_store2:
    # Row i+3
    leaq    3(%r12), %rcx
    cmpq    %r8, %rcx
    jge     .Lvec_skip_store3
    vmovsd  %xmm3, (%rax,%rcx,8)
.Lvec_skip_store3:

    # Advance i by 4
    addq    $4, %r12
    leaq    4(%r12), %rcx      # i+4
    cmpq    %r8, %rcx
    jle     .Lvec_outer

.Lvec_done:
    # Restore stack pointer
    movq    %r15, %rsp

    # If we have leftover rows (n % 4 != 0), handle scalarly
    cmpq    %r12, %r8
    je      .Ldone

.Lscalar_loop:
    # For i = r12 .. n-1, compute y[i] = sum L[i*n+j]*x[j] for j<=i
    movq    %r12, %rbx          # i
    imulq   %r8, %rbx           # i*n

.Lscalar_i_loop:
    cmpq    %r8, %r12
    jge     .Ldone

    # zero sum
    xorpd   %xmm0, %xmm0

    xorq    %r14, %r14          # j = 0

.Lscalar_j_loop:
    cmpq    %r12, %r14          # j <= i ?
    jg      .Lscalar_store

    # sum += L[i*n+j] * x[j]
    movq    %rbx, %rax
    addq    %r14, %rax          # i*n + j
    vmovsd  (%r9,%rax,8), %xmm1
    vmovsd  (%r10,%r14,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    incq    %r14
    jmp     .Lscalar_j_loop

.Lscalar_store:
    vmovsd  %xmm0, (%r11,%r12,8)

    incq    %r12
    addq    %r8, %rbx           # i*n increases by n
    jmp     .Lscalar_i_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size trmv, .-trmv
