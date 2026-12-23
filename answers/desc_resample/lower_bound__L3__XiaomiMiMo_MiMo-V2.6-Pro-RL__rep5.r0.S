/*
 * void lower_bound(long n, const long *sorted, long q,
 *                  const long *keys, long *idx);
 *
 * idx[i] = smallest j with sorted[j] >= keys[i], or n if there is none.
 *
 * Two implementations:
 *
 *  n <= 32 : AVX2 scan.  Because `sorted` is non-decreasing, the answer is
 *            exactly the number of elements of `sorted` that are < key.
 *            Four elements are compared at a time and the number of elements
 *            below the key of a 4-element block is obtained from a 4 bit mask.
 *
 *  n >  32 : branchless binary searches (no data dependent branches, so
 *            nothing is ever mispredicted), two keys at a time so that the
 *            independent load chains can overlap.
 *
 * Bounds discussion (why nothing is read out of bounds):
 *   The search maintains base + count <= n and therefore
 *   mid = base + (count >> 1) <= n-1 whenever count > 0.
 *   Additionally each key is clamped to `last = sorted[n-1]`; since
 *   sorted[n-1] >= min(key,last), the lower bound found by the search is
 *   always <= n-1.  A search is thus always stable and safe once its count
 *   reaches 0 (its boolean test sorts... i.e. sorted[base] >= key always holds),
 *   which is what makes it possible to run two searches in lockstep.
 *   The only case where the result is n (key > last) is fixed up afterwards.
 *
 * Clobbers only caller-saved registers (rbx, r12, r13, r14 are saved).
 * Does not call anything.
 */

        .text
        .globl  lower_bound
        .type   lower_bound, @function

lower_bound:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14

        /*  rdi = n | rsi = sorted | rdx = q | rcx = keys | r8 = idx  */

        cmpq    $33, %rdi               /* small arrays: AVX2 scan      */
        jbe     .Lsmall

        testq   %rdx, %rdx
        jz      .Ldone

        testb   $1, %dl                 /* handle the odd key first     */
        jz      .Lkey2

        /* ---------------- one key (q is odd) ---------------- */
        movq    (%rcx), %r11
        cmpq    -8(%rsi,%rdi,8), %r11   /* key - sorted[n-1]            */
        cmovg   -8(%rsi,%rdi,8), %r11   /* key = min(key, last)         */
        xorl    %r9d, %r9d              /* base  = 0                    */
        movq    %rdi, %r10              /* count = n                    */

.Lsearch1:                              /* base = result, count = size  */
        movq    %r10, %rax
        shrq    $1, %rax                /* half                         */
        leaq    (%r9,%rax), %rbx        /* mid = base + half            */
        subq    %rax, %r10              /*                              */
        decq    %r10                    /* count - half - 1             */
        cmpq    %r11, (%rsi,%rbx,8)     /* flags = sorted[mid] - key    */
        leaq    1(%rbx), %rbx           /* mid + 1 (lea keeps flags)    */
        cmovl   %rbx, %r9               /* base  = mid+1 if val < key   */
        cmovge  %rax, %r10              /* count = half     otherwise   */
        testq   %r10, %r10
        jnz     .Lsearch1

        movq    (%rcx), %rax
        cmpq    -8(%rsi,%rdi,8), %rax   /* key - last                   */
        movq    %r9, %r11
        cmovg   %rdi, %r11              /* result = n if key > last     */
        movq    %r11, (%r8)

        addq    $8, %rcx
        addq    $8, %r8
        decq    %rdx
        jz      .Ldone

        /* ---------------- two keys per round ---------------- */
.Lkey2:
        movq    (%rcx), %r11            /* effective key A              */
        cmpq    -8(%rsi,%rdi,8), %r11
        cmovg   -8(%rsi,%rdi,8), %r11   /* = min(keyA, last)            */
        movq    8(%rcx), %r14           /* effective key B              */
        cmpq    -8(%rsi,%rdi,8), %r14
        cmovg   -8(%rsi,%rdi,8), %r14   /* = min(keyB, last)            */

        xorl    %r9d, %r9d              /* baseA  = 0                   */
        xorl    %r12d, %r12d            /* baseB  = 0                   */
        movq    %rdi, %r10              /* countA = n                   */
        movq    %rdi, %r13              /* countB = n                   */

.Lsearch2:
        /* ---- search A ---- */
        movq    %r10, %rax
        shrq    $1, %rax
        leaq    (%r9,%rax), %rbx
        subq    %rax, %r10
        decq    %r10
        cmpq    %r11, (%rsi,%rbx,8)     /* flags = val - key            */
        leaq    1(%rbx), %rbx
        cmovl   %rbx, %r9
        cmovge  %rax, %r10

        /* ---- search B ---- */
        movq    %r13, %rax
        shrq    $1, %rax
        leaq    (%r12,%rax), %rbx
        subq    %rax, %r13
        decq    %r13
        cmpq    %r14, (%rsi,%rbx,8)
        leaq    1(%rbx), %rbx
        cmovl   %rbx, %r12
        cmovge  %rax, %r13

        movq    %r10, %rax
        orq     %r13, %rax              /* both searches done?          */
        jnz     .Lsearch2

        /* ---- store the two results ---- */
        movq    (%rcx), %r11
        cmpq    -8(%rsi,%rdi,8), %r11   /* keyA - last                  */
        movq    %r9, %rax
        cmovg   %rdi, %rax              /* result = n if keyA > last    */
        movq    %rax, (%r8)

        movq    8(%rcx), %r14
        cmpq    -8(%rsi,%rdi,8), %r14   /* keyB - last                  */
        movq    %r12, %rax
        cmovg   %rdi, %rax              /* result = n if keyB > last    */
        movq    %rax, 8(%r8)

        addq    $16, %rcx
        addq    $16, %r8
        subq    $2, %rdx
        jnz     .Lkey2

        jmp     .Ldone

/* ---------------- n <= 32 : AVX2 scan ---------------- */
/* result = number of elements of sorted that are < key  */

.Lsmall:
        testq   %rdx, %rdx
        jz      .Ldone
        movq    %rdi, %r10
        shrq    $2, %r10                /* number of 4 element blocks   */
        movq    %rdi, %r12
        andq    $3, %r12                /* 0..3 trailing elements       */

.Lsmall_key:
        vpbroadcastq (%rcx), %ymm0      /* key in all four lanes        */
        xorl    %r9d, %r9d              /* result                       */
        movq    %rsi, %r11              /* scan pointer                 */
        movq    %r10, %rax              /* block counter                */

.Lsmall_block:
        testq   %rax, %rax
        jz      .Lsmall_tail
        vmovdqu (%r11), %ymm1
        vpcmpgtq %ymm1, %ymm0, %ymm2    /* all 1s where sorted[i] < key */
        vmovmskpd %ymm2, %ebx           /* 4 sign bits, one per lane    */
        xorl    $0xf, %ebx              /* invert the four bits         */
        orl     $0x10, %ebx             /* sentinel bit                 */
        bsfl    %ebx, %ebx              /* # of elements < key (0..4)   */
        addq    %rbx, %r9
        addq    $32, %r11
        decq    %rax
        cmpl    $4, %ebx                /* short block => rest is >=key */
        je      .Lsmall_block
        jmp     .Lsmall_store

.Lsmall_tail:
        movq    (%rcx), %rbx            /* key for scalar compares      */
        movq    %r12, %rax
.Lsmall_tail_loop:
        testq   %rax, %rax
        jz      .Lsmall_store
        cmpq    %rbx, (%r11)            /* sorted[ptr] - key            */
        jge     .Lsmall_store
        incq    %r9
        addq    $8, %r11
        decq    %rax
        jmp     .Lsmall_tail_loop

.Lsmall_store:
        movq    %r9, (%r8)
        addq    $8, %rcx
        addq    $8, %r8
        decq    %rdx
        jnz     .Lsmall_key

.Ldone:
        vzeroupper
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   lower_bound, .-lower_bound
        .section .note.GNU-stack,"",@progbits
