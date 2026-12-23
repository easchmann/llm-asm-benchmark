/* void bicg(long m, long n, const double *A,
 *           double *s, double *q,
 *           const double *p, const double *r);
 */
    .text
    .globl bicg
    .type bicg, @function
bicg:
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12        /* m */
    movq %rsi, %r13        /* n */
    movq %rdx, %r14        /* A current row */
    movq %rcx, %r15        /* s base */
    movq %r9,  %rbp        /* p base */
    movq 48(%rsp), %r8     /* r base */
    /* rdi(7th arg saved to r8), also need p to stay? I'll keep p in rbp */
    movq %r8, %rax        /* r base */
    /* Alt: save r ptr to rbp too... hmm need both p and r. */

Let me re-allocate: 
- r12 = m
- r13 = n
- r14 = Aptr (advances)
- r15 = s base
- rbp = rptr (advances)   -- origin r[]
- r8 = qptr (advances) -- origin q[]
- r9 = pptr (advances) -- origin p[]

Registries used inside loop: rax, rcx, rdx, rdi, rsi free.

OK let's write it concretely.

