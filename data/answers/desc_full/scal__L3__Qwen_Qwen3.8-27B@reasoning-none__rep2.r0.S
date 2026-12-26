    .text
    .globl scal
    .type scal, @function

scal:
    # rdi = n, xmm0 = a, rsi = x
    # n >= 1

    # Store 'a' in a register for reuse. We'll use xmm1 for the scalar a.
    movapd  xmm1, xmm0

    # We'll loop over the array.
    # rdx = counter (remaining elements)
    # r8 = pointer to current position

    movq    %rdi, %rdx        # rdx = n
    lea     (%rsi, %rdi, 8), %r8   # r8 = x + n*8 (end pointer)

.Lloop:
    cmpq    $1, %rdx
    jle     .Ltail            # if n <= 1, go to tail

    # Process 4 doubles at a time using AVX (ymm registers hold 4 doubles)
    # Actually, let's process using SSE2 for simplicity, 2 at a time, 
    # or use AVX 4 at a time.
    # Let's use AVX: ymm can hold 4 doubles (32 bytes).
    # But we need to be careful about alignment. The problem doesn't guarantee alignment.
    # For simplicity and correctness without alignment assumptions, let's just do scalar
    # loads and stores, or use unaligned AVX loads.
    # Unaligned AVX loads are fine.

    # Actually, let's just do a simple loop processing one element at a time 
    # for maximum simplicity and correctness, since the problem is small.
    # But let's try to be a bit smarter with 2 at a time using SSE2.

    # Let's just do one at a time for clarity. The overhead of the loop is fine.
.Lbody:
    cmpq    $1, %rdx
    jle     .Ltail

    # Load x[i], multiply by a, store back
    movapd  xmm2, (%rsi)
    mulsd   xmm2, xmm1
    movapd  (%rsi), xmm2
    addq    $8, %rsi
    decq    %rdx
    jmp     .Lbody

.Ltail:
    # Handle the last 1 element
    testq   %rdx, %rdx
    je      .Ldone

    movapd  xmm2, (%rsi)
    mulsd   xmm2, xmm1
    movapd  (%rsi), xmm2

.Ldone:
    ret

    .size scal, .-scal
