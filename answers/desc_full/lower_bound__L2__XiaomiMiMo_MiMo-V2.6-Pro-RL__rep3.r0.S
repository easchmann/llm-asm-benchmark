    .text
    .globl  lower_bound
    .type   lower_bound, @function

/*
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 *   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
 *
 * Algorithm (branchless binary search):
 *
 *   lo = 0, hi = n
 *   repeat k = bsr(n)+1 times:
 *       mid = (lo + hi) >> 1
 *       if (sorted[mid] < key) lo = mid + 1; else hi = mid;
 *   answer = lo
 *
 * The number of iterations k always drives hi - lo to 0 because
 * (hi - lo) is at least halved every iteration, and 2^k > n.
 *
 * The only corner case is the state lo == hi == n (answer == n), where
 * mid would become n and sorted[n] would be read outside the array.
 * This is fixed by clamping mid to n-1: in that state sorted[n-1] < key
 * holds, the update leaves the state unchanged (lo stays n) and no
 * out-of-bounds access happens.  For every other state mid <= hi-1 <= n-1,
 * so the clamp is a no-op.
 *
 * Four keys are searched in parallel (interleaved), which hides the load
 * latency and keeps several random accesses in flight.
 *
 * Stack frame (after the 6 register saves):
 *   0(%rsp)  = n - 1        (clamp bound)
 *   8(%rsp)  = #iterations
 *  16(%rsp)  = n
 *  24(%rsp)  = tail count (q & 3)
 */

lower_bound:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $32, %rsp

    movq    %rdi, 16(%rsp)          /* save n                        */
    leaq    -1(%rdi), %rax
    movq    %rax, 0(%rsp)           /* n-1                           */
    movq    %rdi, %rax
    bsrq    %rax, %rax
    incl    %eax                    /* k = bsr(n) + 1                */
    movq    %rax, 8(%rsp)

    movq    %rsi, %r12              /* r12 = sorted                  */
    movq    %rcx, %r13              /* r13 = keys cursor             */
    movq    %r8,  %r14              /* r14 = idx cursor              */

    movq    %rdx, %rcx
    movq    %rdx, %rax
    andq    $3, %rax                /* tail = q & 3                  */
    movq    %rax, 24(%rsp)
    shrq    $2, %rcx                /* batches = q >> 2              */
    testq   %rcx, %rcx
    je      .Ltail

    .p2align 4
.Lbatch_loop:
    /* initialise the four searches: lo = 0, hi = n */
    xorq    %r8,  %r8
    xorq    %r10, %r10
    xorq    %rax, %rax
    xorq    %rbp, %rbp
    movq    16(%rsp), %r9
    movq    %r9, %r11
    movq    %r9, %rbx
    movq    %r9, %rdi
    movq    8(%rsp), %r15           /* iteration counter             */

    .p2align 4
.Lsearch4:

    /* ---------- key 0 : lo = r8, hi = r9 ---------- */
    movq    %r8, %rsi
    addq    %r9, %rsi
    shrq    %rsi                    /* mid                            */
    cmpq    0(%rsp), %rsi
    cmovaq  0(%rsp), %rsi           /* mid = min(mid, n-1)            */
    movq    (%r12,%rsi,8), %rdx     /* val = sorted[mid]              */
    cmpq    0(%r13), %rdx           /* val - key                      */
    cmovgeq %rsi, %r9               /* hi = mid   if val >= key       */
    leaq    1(%rsi), %rdx           /* mid + 1                        */
    cmovlq  %rdx, %r8               /* lo = mid+1 if val <  key       */

    /* ---------- key 1 : lo = r10, hi = r11 ---------- */
    movq    %r10, %rsi
    addq    %r11, %rsi
    shrq    %rsi
    cmpq    0(%rsp), %rsi
    cmovaq  0(%rsp), %rsi
    movq    (%r12,%rsi,8), %rdx
    cmpq    8(%r13), %rdx
    cmovgeq %rsi, %r11
    leaq    1(%rsi), %rdx
    cmovlq  %rdx, %r10

    /* ---------- key 2 : lo = rax, hi = rbx ---------- */
    movq    %rax, %rsi
    addq    %rbx, %rsi
    shrq    %rsi
    cmpq    0(%rsp), %rsi
    cmovaq  0(%rsp), %rsi
    movq    (%r12,%rsi,8), %rdx
    cmpq    16(%r13), %rdx
    cmovgeq %rsi, %rbx
    leaq    1(%rsi), %rdx
    cmovlq  %rdx, %rax

    /* ---------- key 3 : lo = rbp, hi = rdi ---------- */
    movq    %rbp, %rsi
    addq    %rdi, %rsi
    shrq    %rsi
    cmpq    0(%rsp), %rsi
    cmovaq  0(%rsp), %rsi
    movq    (%r12,%rsi,8), %rdx
    cmpq    24(%r13), %rdx
    cmovgeq %rsi, %rdi
    leaq    1(%rsi), %rdx
    cmovlq  %rdx, %rbp

    decq    %r15
    jnz     .Lsearch4

    /* store the four answers and advance the cursors */
    movq    %r8,  0(%r14)
    movq    %r10, 8(%r14)
    movq    %rax, 16(%r14)
    movq    %rbp, 24(%r14)
    addq    $32, %r13
    addq    $32, %r14
    decq    %rcx
    jnz     .Lbatch_loop

    .p2align 4
.Ltail:
    movq    24(%rsp), %rbp          /* remaining keys (0..3)          */
    testq   %rbp, %rbp
    jz      .Ldone

    .p2align 4
.Ltail_loop:
    xorq    %rax, %rax              /* lo = 0                         */
    movq    16(%rsp), %rbx          /* hi = n                         */
    movq    8(%rsp), %rdi           /* iteration counter              */

    .p2align 4
.Ltail_inner:
    movq    %rax, %rsi
    addq    %rbx, %rsi
    shrq    %rsi                    /* mid                            */
    cmpq    0(%rsp), %rsi
    cmovaq  0(%rsp), %rsi           /* mid = min(mid, n-1)            */
    movq    (%r12,%rsi,8), %rdx
    cmpq    (%r13), %rdx
    cmovgeq %rsi, %rbx
    leaq    1(%rsi), %rdx
    cmovlq  %rdx, %rax
    decq    %rdi
    jnz     .Ltail_inner

    movq    %rax, (%r14)
    addq    $8, %r13
    addq    $8, %r14
    decq    %rbp
    jnz     .Ltail_loop

.Ldone:
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   lower_bound, .-lower_bound

    .section .note.GNU-stack,"",@progbits
