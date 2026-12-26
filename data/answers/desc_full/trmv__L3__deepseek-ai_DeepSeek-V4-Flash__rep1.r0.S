    .text
    .globl trmv
    .type trmv, @function

# void trmv(long n, const double *L, const double *x, double *y)
# rdi = n, rsi = L, rdx = x, rcx = y

trmv:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Move arguments to more convenient registers
    movq    %rdi, %r12          # n
    movq    %rsi, %r13          # L base
    movq    %rdx, %r14          # x base
    movq    %rcx, %r15          # y base

    # If n is 0, we can return immediately (though n >= 1 per spec)
    testq   %r12, %r12
    jz      .Ldone

    # Zero out y vector
    xorl    %eax, %eax
    leaq    (%r15), %rdi
    movq    %r12, %rcx
    rep stosq                    # store qwords of zero (fast)

    # Outer loop over rows i = 0 .. n-1
    xorq    %r8, %r8             # i = 0
.Lrow_loop:
    # Compute row pointer: L + i*n
    movq    %r8, %rax
    imulq   %r12, %rax
    leaq    (%r13,%rax,8), %r9   # row_ptr = L + i*n*8

    # Accumulate dot product of row i with x[0..i]
    vxorpd  %ymm0, %ymm0, %ymm0  # accumulator for 4 doubles
    xorq    %r10, %r10           # j = 0

    # Process j in blocks of 4, but only up to i (inclusive)
    # Since j <= i, still we might have i < 4
    leaq    1(%r8), %rax         # count = i+1
    movq    %rax, %r11           # remaining = i+1

    # Vector loop while remaining >= 4
    cmpq    $4, %r11
    jl      .Lscalar_loop

.Lvector_loop:
    # Load L[i][j..j+3] (j = r10)
    vmovupd (%r9,%r10,8), %ymm1
    # Load x[j..j+3]
    vmovupd (%r14,%r10,8), %ymm2
    vfmadd231pd %ymm2, %ymm1, %ymm0
    addq    $4, %r10             # j += 4
    subq    $4, %r11
    cmpq    $4, %r11
    jge     .Lvector_loop

    # Horizontal add of ymm0 to get double
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm0, %xmm1, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovddup %xmm0, %xmm0        # broadcast sum to both lanes
    vmovsd  %xmm0, (%r15,%r8,8)  # store as y[i]

    # Prepare for scalar tail if any
    cmpq    $0, %r11
    je      .Lrow_done

.Lscalar_loop:
    # Load L[i][j] and x[j], multiply-accumulate into scalar
    movsd   (%r9,%r10,8), %xmm1
    movsd   (%r14,%r10,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   (%r15,%r8,8), %xmm1
    movsd   %xmm1, (%r15,%r8,8)
    incq    %r10
    decq    %r11
    jnz     .Lscalar_loop

.Lrow_done:
    incq    %r8                  # i++
    cmpq    %r12, %r8
    jl      .Lrow_loop

.Ldone:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size trmv, .-trmv
