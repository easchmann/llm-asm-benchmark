    .text
    .globl scal
    .type scal, @function
scal:
    # void scal(long n, double a, double *x)
    # System V calling convention (x86-64 Linux):
    #   rdi  = n
    #   xmm0 = a (double)
    #   rdx  = x (pointer to double array)

    # Save callee-saved registers we will use
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    # Broadcast a from xmm0 to ymm0
    vbroadcastsd  %xmm0, %ymm0    # ymm0 = a broadcast to 4 doubles

    # Save a to xmm1 for scalar tail
    movapd  %xmm0, %xmm1

    # Set up pointers
    movq    %rdx, %r12            # r12 = x (current pointer)
    leaq    0(,%rdi,8), %r13      # r13 = n * 8 (byte offset)
    addq    %r12, %r13            # r13 = x + n*8 (end pointer)

    # Main vector loop: process 4 doubles (32 bytes) at a time
    # Condition: at least 32 bytes remain (r13 - r12 >= 32)

.Lmain_loop:
    # Check: r12 + 32 <= r13 ?
    # Equivalent: r13 - r12 >= 32
    # Use leaq and cmp for efficiency
    leaq    32(%r12), %rbx
    cmpq    %rbx, %r13
    jg      .Ltail                # if r13 < r12+32, not enough for 4 doubles

    # Load 4 doubles
    vmovdqu 0(%r12), %ymm1        # load 4 doubles
    # Multiply by a
    vmulpd  %ymm0, %ymm1, %ymm1   # ymm1 = ymm1 * a
    # Store back
    vmovdqu %ymm1, 0(%r12)        # store 4 doubles
    # Advance pointer by 32 bytes
    addq    $32, %r12

    jmp     .Lmain_loop

.Ltail:
    # Handle remaining 0-3 doubles with scalar SSE2
    # While r12 < r13
    cmpq    %r12, %r13
    jge     .Lend_tail            # if no elements left, skip to end

.Ltail_loop:
    movsd   0(%r12), %xmm0        # load one double
    mulsd   %xmm1, %xmm0          # multiply by a (xmm1 holds a)
    movsd   %xmm0, 0(%r12)        # store back
    addq    $8, %r12              # advance by 8 bytes
    cmpq    %r12, %r13
    jl      .Ltail_loop

.Lend_tail:
    # Restore callee-saved registers
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size scal, .-scal
