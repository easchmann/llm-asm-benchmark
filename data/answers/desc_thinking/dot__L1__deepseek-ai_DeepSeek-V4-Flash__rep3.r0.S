# ------------------------------------------------------------------
# double dot(long n, const double *x, const double *y)
#   rdi = n, rsi = x, rdx = y
#   returns the dot product in xmm0
# ------------------------------------------------------------------

    .text
    .globl  dot
    .type   dot, @function

dot:
    # Check for small n (< 4) to use scalar path
    cmp     $4, %rdi
    jl      .Lscalar

    # Vectorized path: process 4 doubles at a time (AVX2)
    # We'll accumulate in ymm0 (and later reduce), but for simplicity
    # we'll use a scalar accumulator for the tail.
    vxorpd  %ymm0, %ymm0, %ymm0        # accumulator = 0 (4 doubles)
    xor     %eax, %eax                 # i = 0

    # Number of vector iterations = n / 4
    mov     %rdi, %r8
    shr     $2, %r8                    # r8 = n / 4
    test    %r8, %r8
    jz      .Ltail                     # if zero, skip loop

.Lvector_loop:
    vmovupd (%rsi,%rax,8), %ymm1       # load x[i..i+3]
    vmovupd (%rdx,%rax,8), %ymm2       # load y[i..i+3]
    vmulpd  %ymm2, %ymm1, %ymm1        # x*y elementwise
    vaddpd  %ymm1, %ymm0, %ymm0        # accumulate
    add     $4, %rax
    dec     %r8
    jnz     .Lvector_loop

    # Reduce the 4 lanes in ymm0 to one scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0        # xmm0 = low + high
    vhaddpd %xmm0, %xmm0, %xmm0        # horizontal add (low+high) -> both lanes same
    # Now xmm0[0] contains the partial sum

    # Tail: process remaining elements (n % 4)
.Ltail:
    mov     %rdi, %r8
    and     $3, %r8                    # r8 = n % 4
    test    %r8, %r8
    jz      .Ldone

    # Continue scalar accumulation from the current partial if any
    # If we came from vector loop, rax already points at next unprocessed index
    # If n<4 initially, rax=0 and xmm0=0
    # Use xmm0 as scalar accumulator already set.
    # For simplicity, we can also just do a scalar loop from index rax.
    # But handle case where vector loop didn't run: xmm0 might not be zero
    # Better: Save partial sum properly.
    # We'll just write a generic scalar tail loop.

.Lscalar_tail:
    # at this point: rax = current index (maybe 0 if n<4)
    # xmm0 = accumulator (might be partial from vector loop)
    # process from rax to n-1
    mov     %rdi, %rcx                 # n
    sub     %rax, %rcx                 # remaining count
    test    %rcx, %rcx
    jle     .Ldone

.Lscalar_loop:
    movsd   (%rsi,%rax,8), %xmm1       # load x[i]
    mulsd   (%rdx,%rax,8), %xmm1       # multiply by y[i]
    addsd   %xmm1, %xmm0               # add to accumulator
    inc     %rax
    dec     %rcx
    jnz     .Lscalar_loop
    jmp     .Ldone

# Pure scalar path for n < 4
.Lscalar:
    vxorpd  %xmm0, %xmm0, %xmm0        # zero accumulator
    xor     %eax, %eax
    mov     %rdi, %rcx
    test    %rcx, %rcx
    jle     .Ldone
    jmp     .Lscalar_loop

.Ldone:
    # Result is in xmm0[0] (low 64 bits). Return.
    ret

.size   dot, .-dot
.section .note.GNU-stack,"",@progbits
