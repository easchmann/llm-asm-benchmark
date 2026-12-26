# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
# Computes s = A^T r (m elements) and q = A p (n elements).
# A is n x m, row-major.
#
# GNU assembler, AT&T syntax, System V AMD64 ABI.
# Uses only AVX (VEX-encoded SSE/AVX instructions); no FMA, no AVX-512.

    .text
    .globl bicg
bicg:
    push   %rbx
    push   %rbp
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    /* argument registers on entry:
       rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p,
       [rsp_on_entry + 8]  = r  (7th arg)  -> now at [rsp + 56] after 6 pushes
       [rsp_on_entry + 16] = p? no: p is 6th arg (r9); 8th arg unused       */

    mov    %r9,  %r14              /* p base pointer                      */
    mov    56(%rsp), %r15          /* r pointer (7th argument)            */
    mov    %rcx, %r12              /* s base pointer                      */
    mov    %r8,  %r13              /* q base pointer                      */
    mov    %rdi, %r10              /* m                                   */
    mov    %rsi, %r11              /* number of rows remaining            */
    /* rdx already holds A -> will be advanced to current row start */

.rowloop:
    /* broadcast r[i] */
    vbroadcastsd (%r15), %ymm7
    add    $8, %r15

    mov    %r12, %rcx              /* running pointer into s              */
    mov    %r14, %rbp              /* running pointer into p              */
    mov    %r10, %rax              /* elements remaining in this row      */

    /* vector accumulator for q[i] */
    vxorpd %xmm6, %xmm6, %xmm6
    /* scalar accumulator for the tail part of q[i] */
    vxorpd %xmm8, %xmm8, %xmm8

.vloop:
    cmp    $4, %rax
    jl     .tail

    vmovupd (%rbp), %ymm0         /* p[j..j+3]                           */
    vmovupd (%rdx), %ymm1         /* A[i][j..j+3]                        */

    /* s[j..j+3] += A[i][j..j+3] * r[i] */
    vmulpd %ymm1, %ymm7, %ymm3
    vmovupd (%rcx), %ymm2
    vaddpd %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%rcx)

    /* q_partial += A[i][j..j+3] * p[j..j+3] */
    vmulpd %ymm1, %ymm0, %ymm4
    vaddpd %ymm4, %ymm6, %ymm6

    add    $32, %rbp
    add    $32, %rcx
    add    $32, %rdx
    sub    $4, %rax
    jmp    .vloop

.tail:
    test   %rax, %rax
    jz     .rowend
.stail:
    vmovsd (%rdx), %xmm0          /* A[i][j]                             */

    /* s[j] += A[i][j] * r[i] */
    vmulsd %xmm0, %xmm7, %xmm1
    vmovsd (%rcx), %xmm2
    vaddsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%rcx)

    /* q_partial += A[i][j] * p[j] */
    vmovsd (%rbp), %xmm3
    vmulsd %xmm3, %xmm0, %xmm4
    vaddsd %xmm4, %xmm8, %xmm8

    add    $8, %rbp
    add    $8, %rcx
    add    $8, %rdx
    dec    %rax
    jnz    .stail

.rowend:
    /* horizontal sum of the 4-lane vector accumulator */
    vextractf128 $1, %ymm6, %xmm0
    vaddpd %xmm0, %xmm6, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    /* add the scalar tail accumulator */
    vaddsd %xmm8, %xmm0, %xmm0
    vmovsd %xmm0, (%r8)
    add    $8, %r8

    /* advance rdx to the start of the next row:
       exactly m doubles (8*m bytes) were consumed this row */
    dec    %r11
    jnz    .rowloop

    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    ret
