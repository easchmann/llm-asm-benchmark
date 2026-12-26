    .text
    .globl dot
    .type dot, @function

dot:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments
    movq    %rdi, %r12    # n
    movq    %rsi, %r13    # x
    movq    %rdx, %r14    # y

    # Initialize accumulator to zero
    vxorpd  %ymm0, %ymm0, %ymm0

    # Main vectorized loop: process 4 doubles at a time
.Lmain_loop:
    cmpq    $4, %r12
    jb      .Ltail

    # Load 4 doubles from x and y
    vmovupd (%r13), %ymm1
    vmovupd (%r14), %ymm2

    # Multiply and add to accumulator
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    # Advance pointers and decrement counter
    addq    $32, %r13
    addq    $32, %r14
    subq    $4, %r12
    jmp     .Lmain_loop

.Ltail:
    # Unpack the 4 lanes of ymm0 into scalar accumulators
    # Lane 0: low 64 bits of ymm0
    movq    %xmm0, %rax
    movq    %rax, %xmm4

    # Lane 1: high 64 bits of ymm0
    vmovhpd %ymm0, %xmm5

    # Lane 2: low 64 bits of ymm8 (upper half of ymm0)
    vextractf128 $1, %ymm0, %xmm8
    movq    %xmm8, %rax
    movq    %rax, %xmm6

    # Lane 3: high 64 bits of ymm8
    vmovhpd %ymm8, %xmm7

    # Tail loop: process remaining 0-3 elements
    # Use r15 as the tail counter
    movq    %r12, %r15

.Ltail_loop:
    testq   %r15, %r15
    jz      .Ltail_done

    # Load scalar x and y
    movsd   (%r13), %xmm3
    movsd   (%r14), %xmm2

    # Multiply
    vmulsd  %xmm2, %xmm3, %xmm3

    # Add to the appropriate lane accumulator
    # The lane index is (number of elements processed so far) % 4
    # But since we're in the tail, the lane index for the first tail element
    # is (n % 4) % 4, which is just 0 for the first one, 1 for second, etc.
    # Actually, we can track which lane we're on by the count of elements
    # we've already processed in the main loop: main_processed = original_n - r12
    # But simpler: since r12 started as n and we subtracted 4 each main iteration,
    # r12 is now n % 4. The tail elements are at indices:
    #   0: lane 0
    #   1: lane 1
    #   2: lane 2
    #   3: lane 3
    # We can use a small switch or conditional moves.

    # Since there are at most 3 tail iterations, we can just use a simple approach:
    # The first tail element goes to lane 0, second to lane 1, etc.
    # But wait, this is only true if we processed n%4 elements in the main loop
    # such that the remaining are 0,1,2,3. The first remaining element is at
    # index (original_n - r12), which modulo 4 gives us the lane.
    # Since original_n - r12 is a multiple of 4 (from main loop), the first
    # tail element is at a multiple of 4, so lane 0. Next is lane 1, etc.

    # Use a simple loop with a lane counter
    # Actually, let's just process them sequentially. We'll use a temporary
    # to track which lane we're adding to.

    # Simplest: since max 3 iterations, just unroll conceptually
    # First tail element -> lane 0
    # Second tail element -> lane 1
    # Third tail element -> lane 2

    # But we don't know how many we have. Let's use r15 as counter and
    # also track lane index. Since lane = (elements_done_in_tail) % 4,
    # and elements_done_in_tail = (original_r12 - current_r15), but
    # original_r12 was n%4, so:
    #   tail element 0: done=0, lane=0
    #   tail element 1: done=1, lane=1
    #   tail element 2: done=2, lane=2

    # So we can just add to the right register based on which iteration it is.
    # Let's use a different approach: process one at a time and use
    # conditional logic.

    # Actually, the cleanest way given the small tail: just handle each
    # possible count explicitly. But a loop is fine too.

    # Let me re-think: I'll just use a simple counter and add to the
    # correct register. I'll store the lane index in a register.
    # But that's overkill. Let me just do:
    # If this is the 1st tail element (r15 before decrement was 3,2,1,0?)
    # No, r15 counts down from r12 (which is n%4, so 0,1,2, or 3).

    # Let me just unroll the tail handling based on r12 value before entering
    # the tail loop. Actually, let me just handle it in a simple way:
    # Process one element, then check if more remain.

    # The lane for the k-th tail element (k=0,1,2) is k.
    # So:
    #   1st tail element: addsd to %xmm4 (lane 0)
    #   2nd tail element: addsd to %xmm5 (lane 1)
    #   3rd tail element: addsd to %xmm6 (lane 2)

    # Let me just do it explicitly:
    cmpq    $3, %r15
    jae     .Ltail_first
    # Fall through if r15 < 3... wait, this is getting messy.

    # Let me just use a simple loop where I keep track of which accumulator
    # to use. I'll use a register to hold the accumulator offset or just
    # branch.

    # Actually, the simplest robust approach: since we know the tail is at
    # most 3 elements, and they go to lanes 0, 1, 2 respectively (because
    # the main loop consumed multiples of 4), I can just process them in
    # order and add to the right register. Let me use a small loop.

    # I'll use %rbx as a temporary lane index (0, 1, 2)
    xorl    %ebx, %ebx    # lane index = 0

.Ltail_iter:
    testq   %r15, %r15
    jz      .Ltail_done

    movsd   (%r13), %xmm3
    movsd   (%r14), %xmm2
    vmulsd  %xmm2, %xmm3, %xmm3

    # Add to the appropriate accumulator based on %ebx
    cmpq    $0, %rbx
    je      .Ladd_lane0
    cmpq    $1, %rbx
    je      .Ladd_lane1
    cmpq    $2, %rbx
    je      .Ladd_lane2
    # Should not reach here for 3 or fewer tail elements
    nop

.Ladd_lane0:
    addsd   %xmm3, %xmm4
    incq    %rbx
    addq    $8, %r13
    addq    $8, %r14
    decq    %r15
    jmp     .Ltail_iter

.Ladd_lane1:
    addsd   %xmm3, %xmm5
    incq    %rbx
    addq    $8, %r13
    addq    $8, %r14
    decq    %r15
    jmp     .Ltail_iter

.Ladd_lane2:
    addsd   %xmm3, %xmm6
    incq    %rbx
    addq    $8, %r13
    addq    $8, %r14
    decq    %r15
    jmp     .Ltail_iter

.Ltail_first:
    # This path is not needed since r15 <= 3 always. Remove this label.
    jmp     .Ltail_done

.Ltail_done:
    # Final summation: combine the 4 partial sums
    addsd   %xmm5, %xmm4    # xmm4 = lane0 + lane1
    addsd   %xmm7, %xmm6    # xmm6 = lane2 + lane3
    addsd   %xmm6, %xmm4    # xmm4 = (lane0+lane1) + (lane2+lane3)

    # Move result to xmm0 for return
    movsd   %xmm4, %xmm0

    # Restore registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp

    ret

    .size dot, .-dot
