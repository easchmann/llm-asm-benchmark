/*
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * System V AMD64, GNU assembler (AT&T syntax). AVX only (no AVX-512).
 *
 * rdi = tsteps, rsi = n, rdx = A, rcx = B on entry.
 *
 * Each of the 2*tsteps "half-steps" reads from rdx and writes to rcx,
 * then the two pointers are swapped, so half-steps alternate A->B and
 * B->A.  Element i of the destination gets
 *     dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0
 * for 1 <= i <= n-2.  Elements 0 and n-1 are never written.
 *
 * Register plan:
 *   rdi : remaining half-steps (2 * tsteps)
 *   rsi : n
 *   rdx : source pointer, rcx : destination pointer (swapped each half-step)
 *   rax : index i of the current interior element
 *   r8  : exclusive end of the vector part
 *   r9  : n - 1 (exclusive end of the interior)
 *   ymm2: 3.0 broadcast to four lanes; ymm0/ymm1 temporaries.
 *   Only caller-saved registers are used; nothing needs to be saved.
 *
 * Note (fix to the original plan): the vector end is computed as n-4
 * rather than 1 + ((n-2) & -4).  The last vector iteration starting at
 * i touches source elements i-1 .. i+4 (the load at src+8i+8 reads
 * elements i+1..i+4) and writes elements i..i+3.  Requiring i <= n-5
 * keeps all reads within [0, n-1] and all writes within [1, n-2];
 * with the planned end value those bounds were violated whenever
 * (n-2) is a multiple of 4.  Starting at i = 1 and stepping by 4, the
 * vector part covers 1..(last i + 3) contiguously and the scalar tail
 * handles exactly the remaining interior elements.
 */

    .text
    .globl  jacobi1d
    .type   jacobi1d, @function
jacobi1d:
    vbroadcastsd .Lthree(%rip), %ymm2   # ymm2 = {3.0,3.0,3.0,3.0}
    lea     (%rdi,%rdi), %rdi           # rdi = 2 * tsteps half-steps
    lea     -1(%rsi), %r9               # r9 = n - 1 (exclusive end)
    lea     -4(%rsi), %r8               # r8 = n - 4 (exclusive vector end)

.Lhalf:
    test    %rdi, %rdi
    je      .Ldone
    mov     $1, %eax                    # i = 1 (first interior element)

    /* ---- vector part: i = 1, 5, 9, ... while i < n - 4 ---- */
.Lvec:
    cmp     %r8, %rax                   # i < n-4 ?
    jge     .Lscal
    vmovupd -8(%rdx,%rax,8), %ymm0      # src[i-1 .. i+2]
    vmovupd (%rdx,%rax,8),  %ymm1       # src[i   .. i+3]
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd  8(%rdx,%rax,8), %ymm1      # src[i+1 .. i+4]
    vaddpd  %ymm1, %ymm0, %ymm0
    vdivpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%rax,8)        # dst[i .. i+3]
    add     $4, %rax
    jmp     .Lvec

    /* ---- scalar tail: remaining interior elements up to n-2 ----
       rax already holds the first index not covered by the vector
       part (or 1 when the vector part ran zero iterations). */
.Lscal:
    cmp     %r9, %rax                   # i < n-1 ?
    jge     .Lswap
    vmovsd  -8(%rdx,%rax,8), %xmm0      # src[i-1]
    vaddsd  (%rdx,%rax,8),  %xmm0, %xmm0
    vmovsd   8(%rdx,%rax,8),  %xmm1     # src[i+1]
    vaddsd  %xmm1, %xmm0, %xmm0
    vdivsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%rax,8)        # dst[i]
    inc     %rax
    jmp     .Lscal

.Lswap:
    xchg    %rdx, %rcx                  # swap source and destination
    dec     %rdi
    jmp     .Lhalf

.Ldone:
    vzeroupper
    ret

    .section .rodata
    .align  32
.Lthree:
    .double 3.0, 3.0, 3.0, 3.0
