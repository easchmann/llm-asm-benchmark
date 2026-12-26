# trmv: void trmv(long n, const double *L, const double *x, double *y)
# System V AMD64: n=RDI, L=RSI, x=RDX, y=RCX
# Uses AVX2 for vectorized inner loops, scalar/SSE for tails.
# Preserves callee-saved registers: RBX, RBP, R12-R15.

    .globl trmv
    .text

trmv:
    # Save callee-saved regs and align stack
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp               # maintain 16-byte alignment (rsp % 16 == 0 after pushes)

    # Keep n and row stride in callee-saved regs
    movq    %rdi, %r12             # r12 = n
    leaq    (, %rdi, 8), %r14      # r14 = n * 8 (byte stride per row)

    # Outer loop: i = 0 .. n-1
    xorl    %r8d, %r8d             # r8 = i = 0
.Louter_loop:
    cmpq    %r12, %r8
    jge     .Ldone

    # Compute row pointer for L[i][0] = L + (i*n)*8
    movq    %rsi, %r13
    imulq   %r14, %r8              # r8 = i * n * 8   (temporarily)
    addq    %r8, %r13              # r13 = L + i*n*8
    movq    %rdi, %r8              # r8 = i (restore)

    # Clear accumulator (YMM0) for this row
    vxorpd  %ymm0, %ymm0, %ymm0

    # Inner loop over j = 0 .. i, vectorized by 4
    xorl    %r9d, %r9d             # r9 = j = 0
    movq    %r8, %r10              # r10 = i (loop bound)

.Linner_vec:
    # Check if j + 4 <= i+1  =>  j+3 <= i
    leaq    3(%r9), %r11           # r11 = j+3
    cmpq    %r10, %r11
    jg      .Linner_tail

    # Load 4 doubles from L and x
    vmovupd (%r13, %r9, 8), %ymm1
    vmovupd (%rdx, %r9, 8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm1
    vaddpd  %ymm0, %ymm1, %ymm0

    addq    $4, %r9
    jmp     .Linner_vec

.Linner_tail:
    # Handle remaining (i+1 - j) elements with scalar/SSE
    movq    %r9, %r11              # r11 = j
.Ltail_loop:
    cmpq    %r8, %r11              # while j <= i
    jg      .Lstore_result

    # Scalar multiply-add
    movsd   (%r13, %r11, 8), %xmm1
    mulsd   (%rdx, %r11, 8), %xmm1
    addsd   %xmm1, %xmm0

    incq    %r11
    jmp     .Ltail_loop

.Lstore_result:
    # Horizontal reduction of YMM0: sum of 4 doubles -> XMM0[0]
    vextractf128 $1, %ymm0, %xmm1    # xmm1 = upper 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0      # xmm0 = low+high pair (2 doubles)
    vpermilpd $1, %xmm0, %xmm1       # xmm1 = high double of xmm0
    vaddsd  %xmm1, %xmm0, %xmm0      # xmm0 = scalar sum

    # Store to y[i]
    movsd   %xmm0, (%rcx, %r8, 8)

    # Next i
    incq    %r8
    jmp     .Louter_loop

.Ldone:
    vzeroupper
    # Restore callee-saved regs
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
