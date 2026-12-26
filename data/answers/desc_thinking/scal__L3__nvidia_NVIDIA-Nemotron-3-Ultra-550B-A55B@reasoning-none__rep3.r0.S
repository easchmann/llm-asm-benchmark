.section .text
.globl scal
.type scal, @function

scal:
    # System V AMD64 calling convention:
    # rdi = n (long)
    # rsi = a (double) - passed in xmm0 actually? Wait.
    # The prototype is void scal(long n, double a, double *x)
    # System V AMD64 ABI: 
    # Integer/pointer args: RDI, RSI, RDX, RCX, R8, R9
    # Floating point args: XMM0, XMM1, XMM2, XMM3, XMM4, XMM5, XMM6, XMM7
    # n is long (integer) -> RDI
    # a is double (floating point) -> XMM0
    # x is double* (pointer) -> RSI

    # Wait, checking standard BLAS dscal: dscal_(n, a, x, incx).
    # Here prototype is scal(long n, double a, double *x).
    # Argument 1 (n): RDI
    # Argument 2 (a): XMM0 (since it's double)
    # Argument 3 (x): RSI

    # We need to multiply x[i] by a for i = 0 to n-1.

    # Broadcast scalar 'a' to a vector register.
    # We'll use AVX2 (YMM registers, 256-bit, 4 doubles per register).
    # Fallback to SSE2 if AVX2 not available? Requirement says "may use SSE2, AVX and AVX2".
    # We will write an AVX2 version with a cleanup loop.

    # Check if n <= 0? Requirement says n is at least 1.

    # Setup:
    # RDI = n
    # XMM0 = a
    # RSI = x

    # Broadcast a to YMM0
    vbroadcastsd ymm0, xmm0       # YMM0 = [a, a, a, a]

    # Use RAX as loop counter / index
    mov rax, rdi                  # rax = n
    xor rcx, rcx                  # rcx = index = 0

    # Vector loop: process 4 elements per iteration (YMM)
    # We need n >= 4 for vector loop.
    cmp rax, 4
    jl .L_scalar_loop             # If n < 4, skip vector loop

.L_vector_loop:
    # Load 4 doubles from x + rcx*8
    vmovupd ymm1, [rsi + rcx*8]
    # Multiply
    vmulpd ymm1, ymm1, ymm0
    # Store back
    vmovupd [rsi + rcx*8], ymm1

    add rcx, 4
    cmp rcx, rax
    jl .L_vector_loop             # Continue while rcx + 4 <= n? 
    # Actually loop condition: rcx < n. We increment by 4.
    # We checked n >= 4 initially.
    # Loop runs while rcx <= n - 4.
    # Better: sub rax, 4; cmp rcx, rax; jle ...
    # Or use a counter.
    # Let's use a counter in RDX for remaining elements.
    # Actually simpler: 
    # mov rdx, rdi
    # sub rdx, 4
    # cmp rcx, rdx
    # jle .L_vector_loop
    # But rcx starts at 0.
    # Let's restructure slightly for efficiency.

    # Restructured vector loop:
    # rdi = n
    # rsi = x
    # ymm0 = aaaa
    # rcx = 0
    # Loop:
    #   vmovupd ymm1, [rsi + rcx*8]
    #   vmulpd ymm1, ymm1, ymm0
    #   vmovupd [rsi + rcx*8], ymm1
    #   add rcx, 4
    #   cmp rcx, rdi
    #   jb .L_vector_loop  (Jump if below, i.e., rcx < n)
    # This works but executes one extra iteration check if n not multiple of 4?
    # No, if n=5: rcx=0 -> 4 < 5 (loop). rcx=4 -> 4 < 5 (loop). Loads 4 elements at index 4 (indices 4,5,6,7). Out of bounds!
    # Must ensure we don't read past end.
    # Standard technique: loop while rcx <= n - 4.
    # Calculate limit = n - 4.

    mov rdx, rdi          # rdx = n
    sub rdx, 4            # rdx = n - 4
    xor rcx, rcx          # rcx = 0
    cmp rdx, 0            # Check if n < 4 (unsigned, so if n<4, rdx wraps around huge)
    jb .L_scalar_loop     # If n < 4 (CF=1), skip vector loop. 
                          # Wait, sub rdx, 4. If n=3, rdx = -1 (huge unsigned). cmp rdx, 0 -> rdx > 0. jb not taken.
                          # Need signed comparison or check n < 4 before sub.
    # Better:
    cmp rdi, 4
    jl .L_scalar_loop

    mov rdx, rdi
    sub rdx, 4            # rdx = n - 4 (limit index)
    xor rcx, rcx

.L_vector_loop:
    vmovupd ymm1, [rsi + rcx*8]
    vmulpd ymm1, ymm1, ymm0
    vmovupd [rsi + rcx*8], ymm1
    add rcx, 4
    cmp rcx, rdx
    jle .L_vector_loop    # Continue while rcx <= n-4

    # Now rcx = n - (n%4) effectively? No, rcx stops at largest multiple of 4 <= n.
    # Actually loop runs for rcx = 0, 4, 8 ... up to n-4.
    # After loop, rcx = n - (n % 4) ? Let's trace n=5. rdx=1. rcx=0 -> cmp 0,1 jle -> loop. rcx=4. cmp 4,1 jle false. Exit. rcx=4. Correct.
    # n=4. rdx=0. rcx=0 -> cmp 0,0 jle -> loop. rcx=4. cmp 4,0 false. Exit. rcx=4. Correct.
    # n=6. rdx=2. rcx=0 -> loop. rcx=4. cmp 4,2 false. Exit. rcx=4. Remainder 2.

.L_scalar_loop:
    # Process remaining elements (0 to 3) using scalar SSE2 (XMM)
    # rcx has current index. rdi has n.
    cmp rcx, rdi
    jge .L_done           # If rcx >= n, done

    # Scalar loop
    # We can use xmm0 which still holds 'a' in low 64 bits.
    # Or reload from ymm0. vmovsd xmm1, xmm0.
    # Let's use a scalar register for a. 
    # xmm0 holds a. 
    # Loop:
    #   vmovsd xmm1, [rsi + rcx*8]
    #   vmulsd xmm1, xmm1, xmm0
    #   vmovsd [rsi + rcx*8], xmm1
    #   inc rcx
    #   cmp rcx, rdi
    #   jl .L_scalar_loop

.L_scalar_loop_start:
    vmovsd xmm1, [rsi + rcx*8]
    vmulsd xmm1, xmm1, xmm0
    vmovsd [rsi + rcx*8], xmm1
    inc rcx
    cmp rcx, rdi
    jl .L_scalar_loop_start

.L_done:
    vzeroupper            # Good practice after AVX code before returning to legacy SSE code / caller
    ret

.size scal, .-scal
