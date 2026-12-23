#include <linux/unistd.h>
#include <sys/syscall.h>

.text
.global axpy
.type axpy, @function
axpy:
    # System V AMD64 ABI register usage:
    # RDI = n (long)
    # RSI = a (double) -- but passed in XMM0 for floating point
    # RDX = x (const double*)
    # RCX = y (double*)
    # Actually, standard calling convention:
    # 1st integer arg (n) -> RDI
    # 2nd floating point arg (a) -> XMM0
    # 3rd arg (x) -> RSI
    # 4th arg (y) -> RDX
    # We need to load 'a' into a vector register.

    # Check if n <= 0 (though problem says n >= 1, good practice)
    test    %rdi, %rdi
    jle     .Lend

    # Broadcast scalar 'a' (in xmm0) to all lanes of ymm0 (AVX) or xmm0 (SSE2)
    # We will use AVX2 (YMM registers, 4 doubles per register) for main loop.
    # vbroadcastsd loads a double from memory or xmm register and broadcasts to all lanes.
    # Since 'a' is in xmm0, we can use vbroadcastsd ymm0, xmm0 (requires AVX2)
    # Or vinsertf128 / vpermd etc. vbroadcastsd ymm, xmm is AVX2.
    vbroadcastsd    %xmm0, %ymm0          # ymm0 = [a, a, a, a]

    # Setup pointers
    mov     %rdi, %rax            # rax = n (loop counter / index)
    mov     %rdx, %r8             # r8 = y (destination)
    mov     %rsi, %r9             # r9 = x (source)
    # We will process 4 doubles (32 bytes) per iteration using YMM registers.
    # Calculate number of full vectors: n / 4
    shr     $2, %rax              # rax = n / 4 (number of YMM iterations)
    jz      .Lscalar_loop         # If n < 4, skip vector loop

    # Align loop? Not strictly necessary for correctness, but good for performance.
    # We'll just run the vector loop.

.Lvector_loop:
    # Load 4 doubles from x
    vmovupd (%r9), %ymm1          # ymm1 = x[i..i+3]
    # Load 4 doubles from y
    vmovupd (%r8), %ymm2          # ymm2 = y[i..i+3]
    # Multiply x * a
    vmulpd  %ymm0, %ymm1, %ymm1   # ymm1 = x * a
    # Add to y
    vaddpd  %ymm2, %ymm1, %ymm1   # ymm1 = a*x + y
    # Store result to y
    vmovupd %ymm1, (%r8)          # store y[i..i+3]

    # Increment pointers by 32 bytes (4 * 8)
    add     $32, %r8
    add     $32, %r9
    dec     %rax
    jnz     .Lvector_loop

    # Handle remainder (n % 4)
    # Original n is in rdi. Processed 4 * (original_rax) elements.
    # Remaining = n & 3
    mov     %rdi, %rax
    and     $3, %rax
    jz      .Lend

.Lscalar_loop:
    # Process remaining 1, 2, or 3 elements using scalar SSE2 (xmm)
    # 'a' is still in xmm0 (lower 64 bits). We can use scalar double instructions.
    # Or we could use masked AVX, but scalar is simpler for remainder.
    # xmm0 holds 'a' in low qword.
.Lscalar_loop_start:
    movsd   (%r9), %xmm1          # load x[i]
    mulsd   %xmm0, %xmm1          # xmm1 = a * x[i]
    addsd   (%r8), %xmm1          # xmm1 += y[i]
    movsd   %xmm1, (%r8)          # store y[i]
    add     $8, %r8
    add     $8, %r9
    dec     %rax
    jnz     .Lscalar_loop_start

.Lend:
    # Upper bits of YMM registers must be cleared before calling functions that might use SSE (VZEROUPPER)
    # Since we are returning to caller, and we used VEX-encoded instructions (AVX/AVX2),
    # we must execute vzeroupper to avoid SSE/AVX transition penalties in the caller.
    vzeroupper
    ret

.size axpy, .-axpy
