    .text
    .globl scal
    .type scal, @function
scal:
    # Arguments:
    #   rdi = n (long, element count)
    #   rsi = a (pointer to double, or the double itself?)
    #   rdx = x (pointer to double array)
    #
    # Wait, the function signature is:
    # void scal(long n, double a, double *x)
    #
    # In System V ABI for x86-64 Linux:
    #   Integer/pointer args: rdi, rsi, rdx, rcx, r8, r9
    #   Floating point args: xmm0, xmm1, ...
    #
    # The second argument is `double a`. This is a floating point argument.
    # So it should be in xmm0.
    # Let's re-check the argument mapping.
    #
    # Function: void scal(long n, double a, double *x)
    #
    # Argument 1: long n -> integer -> rdi
    # Argument 2: double a -> floating point -> xmm0
    # Argument 3: double *x -> pointer (integer) -> rdx
    #
    # So:
    #   rdi = n
    #   xmm0 = a
    #   rdx = x
    #
    # Let's update the plan accordingly.
    #
    # 1. Save xmm0 (a) to a vector register, broadcast to ymm0.
    # 2. Also save a to a scalar register for the tail (xmm1).
    # 3. Save callee-saved GPRs if used.
    # 4. Set up pointers: r12 = x, r13 = x + n*8.
    # 5. Main loop with AVX2.
    # 6. Tail loop with scalar SSE2.
    # 7. Restore and return.

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    # We will use ymm0 for broadcast a, ymm1 for temp.
    # We need xmm1 for scalar a in tail.
    # xmm0 currently holds 'a'.

    # Broadcast a (in xmm0) to ymm0
    vbroadcastsdq ymm0, %xmm0   # ymm0 = a broadcast to 4 doubles

    # Save a to xmm1 for scalar tail
    movapd  %xmm0, %xmm1

    # Set up pointers
    # rdi = n, rdx = x
    movq    %rdx, %r12          # r12 = x (current pointer)
    leaq    0(,%rdi,8), %r13    # r13 = n * 8 (byte offset)
    addq    %r12, %r13          # r13 = x + n*8 (end pointer)

    # Main vector loop: process 4 doubles (32 bytes) at a time
    # Condition: r12 + 32 <= r13  =>  r12 <= r13 - 32
    # We'll use a loop with explicit check.

    # Check if at least 4 elements remain
    cmpq    $32, %r13
    jl      .Ltail              # if r13 < 32, skip to tail (but r13 is offset, need to compare with r12)
    
    # Actually, let's use a proper loop condition:
    # while (r12 + 32 <= r13)
    
.Lmain_loop:
    # Check: r12 + 32 <= r13 ?
    # Equivalent: r12 <= r13 - 32
    # Or: r13 - r12 >= 32
    leaq    32(%r12), %rbx
    cmpq    %rbx, %r13
    jle     .Lmain_loop_body

    # Not enough for another 4, go to tail
    jmp     .Ltail

.Lmain_loop_body:
    vmovdqu %ymm1, 0(%r12)      # No wait, we load first
    # Correct sequence:
    vmovdqu 0(%r12), %ymm1      # load 4 doubles
    vmulpd  %ymm0, %ymm1, %ymm1 # ymm1 = ymm1 * ymm0 (a)
    vmovdqu %ymm1, 0(%r12)      # store back
    addq    $32, %r12           # advance by 32 bytes
    jmp     .Lmain_loop

.Ltail:
    # Handle remaining 0-3 doubles with scalar SSE2
    # While r12 < r13
    cmpq    %r12, %r13
    je      .Lend_tail

.Ltail_loop:
    movsd   0(%r12), %xmm0      # load one double
    mulsd   %xmm1, %xmm0        # multiply by a (xmm1 holds a)
    movsd   %xmm0, 0(%r12)      # store back
    addq    $8, %r12            # advance by 8 bytes
    cmpq    %r12, %r13
    jl      .Ltail_loop

.Lend_tail:
    # Restore callee-saved registers
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size scal, .-scal
