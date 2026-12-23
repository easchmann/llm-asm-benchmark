    .text
    .globl jacobi1d
    .type   jacobi1d, @function

    # System V x86-64 calling convention:
    #   %rdi = tsteps
    #   %rsi = n
    #   %rdx = A
    #   %rcx = B

jacobi1d:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Set up registers
    # %r12 = tsteps
    # %r13 = n
    # %r14 = A
    # %r15 = B
    movq    %rdi, %r12
    movq    %rsi, %r13
    movq    %rdx, %r14
    movq    %rcx, %r15

    # n >= 3, tsteps >= 1
    # Number of interior points: m = n - 2
    # We loop over tsteps iterations.
    # Each iteration has two phases:
    #   Phase 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0  for i=1..n-2
    #   Phase 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0  for i=1..n-2

    # We'll use a scalar loop for simplicity and correctness.
    # For each interior index i (from 1 to n-2):
    #   A and B pointers are at offsets.
    #
    # Let's define:
    #   m = n - 2 (number of interior elements)
    #
    # Outer loop: tsteps times
    #   Inner loop 1: for i = 1 to n-2 (m iterations)
    #       B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
    #   Inner loop 2: for i = 1 to n-2 (m iterations)
    #       A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0

    # Compute m = n - 2
    subq    $2, %r13          # %r13 = m = n - 2

    # tsteps loop counter
    # %r14 = A, %r15 = B
    # We'll use %r8 as outer loop counter (tsteps remaining)
    # %r9 as inner loop counter (i index from 1 to n-2, or count remaining)

    # Set up the 3.0 and 1/3.0 constants
    # 3.0 in a double
    # 1/3.0 = 0.3333333333333333...
    # We can do division by 3, or multiply by 1/3.
    # Let's use division by 3.0 for clarity, or multiply by (1.0/3.0).
    # Actually, dividing by 3 is fine. Let's load 3.0 into a register.

    # We'll use xmm0 for the 3.0 constant
    movsd   .LC0, %xmm0       # 3.0

    # Outer loop: repeat tsteps times
    # %r8 = remaining tsteps
    movq    %r12, %r8

.Louter:
    # Phase 1: compute B from A
    # For i = 1 to n-2:
    #   B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
    #
    # A is at %r14, B is at %r15
    # A[i-1] is at %r14 + (i-1)*8
    # A[i]   is at %r14 + i*8
    # A[i+1] is at %r14 + (i+1)*8
    # B[i]   is at %r15 + i*8
    #
    # We'll iterate i from 1 to n-2, which is m values.
    # Let's use a counter for remaining interior elements.
    # We can think of it as: for count = 0 to m-1:
    #   i = count + 1
    #   A[i-1] = A[count]   (offset count*8 from A)
    #   A[i]   = A[count+1] (offset (count+1)*8 from A)
    #   A[i+1] = A[count+2] (offset (count+2)*8 from A)
    #   B[i]   = B[count+1] (offset (count+1)*8 from B)

    # %r9 = remaining interior elements for this phase
    movq    %r13, %r9

    # Pointers: we'll compute base + offset each time, or use a moving pointer.
    # Let's use %rax = A (base), %rbx = B (base)
    # Actually, we'll just compute addresses directly.

.Lphase1:
    # Load A[i-1], A[i], A[i+1]
    # i = 1 initially, so:
    # A[0] at (%r14)
    # A[1] at 8(%r14)
    # A[2] at 16(%r14)
    # B[1] at 8(%r15)

    # General approach: use index-based access.
    # Let's keep a running offset. For phase 1, we need A[i-1], A[i], A[i+1]
    # and write to B[i].
    #
    # Let's use %r10 as the index i (starting at 1, going to n-2)
    # But that's many multiplications. Let's instead use pointer arithmetic.
    #
    # Alternative: use a moving pointer approach.
    # For phase 1:
    #   Let ptrA = A (points to A[0])
    #   We need to read A[0], A[1], A[2] for the first B[1].
    #   After processing B[1], we advance ptrA by 8, and also advance B pointer by 8.
    #   Next iteration: read A[1], A[2], A[3] for B[2].
    #   And so on.
    #
    # So:
    #   %rax = pointer to A[0] (start)
    #   %rbx = pointer to B[0] (start), but we write to B[1] first
    #
    # Let's set:
    #   %rax = A, pointing to A[0]
    #   %rbx = B + 8, pointing to B[1] (first write target)
    #
    # In each iteration:
    #   xmm1 = [rax]        # A[i-1]
    #   xmm2 = 8(rax)       # A[i]
    #   xmm3 = 16(rax)      # A[i+1]
    #   xmm1 = xmm1 + xmm2
    #   xmm1 = xmm1 + xmm3
    #   xmm1 = xmm1 / xmm0  # divide by 3.0
    #   [rbx] = xmm1
    #   rax += 8
    #   rbx += 8
    #   decrement counter

    movq    %r14, %rax      # rax = A
    leaq    8(%r15), %rbx   # rbx = B + 8 (points to B[1])

.Lp1_loop:
    # Load A[i-1], A[i], A[i+1]
    movsd   (%rax), %xmm1       # A[i-1]
    movsd   8(%rax), %xmm2      # A[i]
    movsd   16(%rax), %xmm3     # A[i+1]

    # Sum
    addsd   %xmm2, %xmm1        # xmm1 = A[i-1] + A[i]
    addsd   %xmm3, %xmm1        # xmm1 = A[i-1] + A[i] + A[i+1]

    # Divide by 3
    divsd   %xmm0, %xmm1        # xmm1 = (A[i-1] + A[i] + A[i+1]) / 3.0

    # Store to B[i]
    movsd   %xmm1, (%rbx)

    # Advance pointers
    addq    $8, %rax
    addq    $8, %rbx

    # Decrement counter
    decq    %r9
    jne     .Lp1_loop

    # Phase 2: compute A from B
    # For i = 1 to n-2:
    #   A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
    #
    # Similarly:
    #   %rax = B, pointing to B[0]
    #   %rbx = A + 8, pointing to A[1] (first write target)
    #
    # In each iteration:
    #   xmm1 = [rax]        # B[i-1]
    #   xmm2 = 8(rax)       # B[i]
    #   xmm3 = 16(rax)      # B[i+1]
    #   xmm1 = xmm1 + xmm2
    #   xmm1 = xmm1 + xmm3
    #   xmm1 = xmm1 / xmm0
    #   [rbx] = xmm1
    #   rax += 8
    #   rbx += 8
    #   decrement counter

    movq    %r13, %r9
    movq    %r15, %rax      # rax = B
    leaq    8(%r14), %rbx   # rbx = A + 8 (points to A[1])

.Lp2_loop:
    # Load B[i-1], B[i], B[i+1]
    movsd   (%rax), %xmm1       # B[i-1]
    movsd   8(%rax), %xmm2      # B[i]
    movsd   16(%rax), %xmm3     # B[i+1]

    # Sum
    addsd   %xmm2, %xmm1        # xmm1 = B[i-1] + B[i]
    addsd   %xmm3, %xmm1        # xmm1 = B[i-1] + B[i] + B[i+1]

    # Divide by 3
    divsd   %xmm0, %xmm1        # xmm1 = (B[i-1] + B[i] + B[i+1]) / 3.0

    # Store to A[i]
    movsd   %xmm1, (%rbx)

    # Advance pointers
    addq    $8, %rax
    addq    $8, %rbx

    # Decrement counter
    decq    %r9
    jne     .Lp2_loop

    # Decrement outer loop counter
    decq    %r8
    jne     .Louter

    # Restore registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
.LC0:
    .value 2.00000000000000000000000, 4.940656458412465441765687928682213723650598026143247644262734135885795936382348208050399556766257870724810283980116425800373117243598067499852570301930928945247596091558346991930970458178964182949169349504906463472815708223348801665282163572361607848009419387009521596188501405648275487381326846423359323969319476904170756342438277153102283806549786317843415076304318216493093289156090368375533620972167195821314599751729005481983250265674060590146541840814585299247876946880035457085966569568529113907281017552016766549381387319608436636625410265373948617843278655193800871827757079987158545554794236063134628529997144703078273205465617346726605733547454295772476523310795819260128894040980318146105578456663493755715556745406889386680653496948112056514944876355138899330503195083828918190016000000
    .text
    .size   jacobi1d, .-jacobi1d

    .section .note.GNU-stack,"",@progbits
