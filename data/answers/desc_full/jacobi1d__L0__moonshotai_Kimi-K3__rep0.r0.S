/* jacobi1d --- 1-D Jacobi stencil iteration
 *
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 *   for (long t = 0; t < tsteps; t++) {
 *       for (long i = 1; i < n - 1; i++)
 *           B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0;
 *       for (long i = 1; i < n - 1; i++)
 *           A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0;
 *   }
 *
 * System V AMD64 ABI: rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Register use (all caller-saved, no stack frame needed):
 *   r8   = n - 1   scalar loop bound (i < n-1)
 *   r10  = n - 2   vector loop bound (i < n-2)
 *   r9   = t
 *   rax  = i
 *   xmm3 = {3.0, 3.0}
 *   xmm0-xmm2 = temporaries
 *
 * SSE2 only.  Each lane performs ((x[-1]+x[0])+x[1])/3.0 in the same
 * order as the C code, so results are bit-identical to the scalar loop.
 */
    .text
    .globl  jacobi1d
    .type   jacobi1d, @function
jacobi1d:
    lea     -1(%rsi), %r8         # r8  = n - 1
    lea     -2(%rsi), %r10        # r10 = n - 2
    movapd  .LC3(%rip), %xmm3     # xmm3 = {3.0, 3.0}
    xor     %r9d, %r9d            # t = 0
    cmp     %rdi, %r9
    jge     .Lret                 # nothing to do if tsteps <= 0
.Louter:
    /* ---- B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0, i = 1 .. n-2 ---- */
    mov     $1, %eax
.Lv1:                             # two elements per iteration
    cmp     %r10, %rax
    jge     .Ls1
    movupd  -8(%rdx,%rax,8), %xmm0   # {A[i-1], A[i]}
    movupd  (%rdx,%rax,8), %xmm1     # {A[i],   A[i+1]}
    movupd  8(%rdx,%rax,8), %xmm2    # {A[i+1], A[i+2]}
    addpd   %xmm1, %xmm0
    addpd   %xmm2, %xmm0
    divpd   %xmm3, %xmm0
    movupd  %xmm0, (%rcx,%rax,8)     # {B[i], B[i+1]}
    add     $2, %rax
    jmp     .Lv1
.Ls1:                             # scalar remainder
    cmp     %r8, %rax
    jge     .Ld1
    movsd   -8(%rdx,%rax,8), %xmm0
    addsd   (%rdx,%rax,8), %xmm0
    addsd   8(%rdx,%rax,8), %xmm0
    divsd   %xmm3, %xmm0
    movsd   %xmm0, (%rcx,%rax,8)
    inc     %rax
    jmp     .Ls1
.Ld1:
    /* ---- A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0, i = 1 .. n-2 ---- */
    mov     $1, %eax
.Lv2:                             # two elements per iteration
    cmp     %r10, %rax
    jge     .Ls2
    movupd  -8(%rcx,%rax,8), %xmm0   # {B[i-1], B[i]}
    movupd  (%rcx,%rax,8), %xmm1     # {B[i],   B[i+1]}
    movupd  8(%rcx,%rax,8), %xmm2    # {B[i+1], B[i+2]}
    addpd   %xmm1, %xmm0
    addpd   %xmm2, %xmm0
    divpd   %xmm3, %xmm0
    movupd  %xmm0, (%rdx,%rax,8)     # {A[i], A[i+1]}
    add     $2, %rax
    jmp     .Lv2
.Ls2:                             # scalar remainder
    cmp     %r8, %rax
    jge     .Ld2
    movsd   -8(%rcx,%rax,8), %xmm0
    addsd   (%rcx,%rax,8), %xmm0
    addsd   8(%rcx,%rax,8), %xmm0
    divsd   %xmm3, %xmm0
    movsd   %xmm0, (%rdx,%rax,8)
    inc     %rax
    jmp     .Ls2
.Ld2:
    inc     %r9                   # t++
    cmp     %rdi, %r9
    jl      .Louter
.Lret:
    ret
    .size   jacobi1d, .-jacobi1d

    .section .rodata.cst16,"aM",@progbits,16
    .align 16
.LC3:
    .double 3.0
    .double 3.0

    .section .note.GNU-stack,"",@progbits
