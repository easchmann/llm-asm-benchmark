.section .text
.balign 32
.globl trmv
.type trmv, @function
trmv:
    # System V AMD64 ABI:
    # rdi = n (long)
    # rsi = L (const double *)
    # rdx = x (const double *)
    # rcx = y (double *)

    # Save callee-saved registers
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Register assignment:
    # rbx = n (loop bound)
    # r12 = L base pointer
    # r13 = x base pointer
    # r14 = y base pointer
    # r15 = L_stride (n * 8)
    # rax = i (outer loop index)
    # r8  = j (inner loop element index)
    # rdx = row pointer (L + i * stride)
    # xmm4 = scalar accumulator (low 64 bits)

    movq    %rdi, %rbx        # rbx = n
    movq    %rsi, %r12        # r12 = L
    movq    %rdx, %r13        # r13 = x
    movq    %rcx, %r14        # r14 = y

    # Compute row stride in bytes: n * sizeof(double)
    movq    %rbx, %r15
    imulq   $8, %r15, %r15    # r15 = n * 8

    testq   %rbx, %rbx
    jle     .Lreturn          # n <= 0 (should not happen per spec, but safe)

    xorq    %rax, %rax        # i = 0

.balign 32
.Louter_loop:
    # Loop while i < n
    cmpq    %rbx, %rax
    jge     .Lreturn

    # Compute row pointer: &L[i][0] = L + i * stride
    imulq   %r15, %rax, %rdx  # rdx = i * stride_bytes
    addq    %r12, %rdx        # rdx = &L[i][0]

    # Initialize accumulator to 0
    vxorpd  %xmm4, %xmm4, %xmm4

    # Inner loop: j from 0 to i
    xorq    %r8, %r8          # j = 0 (element index)

    # Check if we can vectorize (i+1 >= 4)
    leaq    1(%rax), %r9      # r9 = i+1 (element count in this row)
    cmpq    $4, %r9
    jl      .Lscalar_loop     # If i+1 < 4, go scalar

    # Vector loop: process 4 elements at a time (AVX2 256-bit = 4 x double)
    # Loop condition: j <= i-3  <=> j+3 <= i
    leaq    -3(%rax), %r10    # r10 = i-3 (max j for vector loop)

.balign 16
.Lvector_loop:
    # Load 4 elements from L row: L[i][j..j+3]
    vmovupd (%rdx, %r8, 8), %ymm0
    # Load 4 elements from x: x[j..j+3]
    vmovupd (%r13, %r8, 8), %ymm1
    # Multiply
    vmulpd  %ymm1, %ymm0, %ymm0
    # Horizontal sum of ymm0 -> xmm0 (low 64 bits = sum of 4 products)
    vextractf128 $1, %ymm0, %xmm2   # xmm2 = high 128 bits (elements 2,3)
    vaddpd  %xmm2, %xmm0, %xmm0     # xmm0 = [e0+e2, e1+e3]
    vhaddpd %xmm0, %xmm0, %xmm0     # xmm0 = [sum_all, sum_all]
    # Add to scalar accumulator (xmm4 low 64 bits)
    vaddsd  %xmm0, %xmm4, %xmm4

    addq    $4, %r8         # j += 4
    cmpq    %r10, %r8
    jle     .Lvector_loop

    # Scalar cleanup for remaining j (j <= i)
.Lscalar_loop:
    cmpq    %rax, %r8
    jg      .Lscalar_done
    vmovsd  (%rdx, %r8, 8), %xmm0   # L[i][j]
    vmulsd  (%r13, %r8, 8), %xmm0, %xmm0 # * x[j]
    vaddsd  %xmm0, %xmm4, %xmm4     # accumulate
    incq    %r8
    jmp     .Lscalar_loop

.Lscalar_done:
    vmovsd  %xmm4, (%r14, %rax, 8)  # y[i] = accumulator

    incq    %rax
    jmp     .Louter_loop

.Lreturn:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size trmv, .-trmv
