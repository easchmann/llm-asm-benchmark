/* lower_bound: branchless binary search, 4 keys in flight.
   void lower_bound(long n, const long *sorted, long q,
                    const long *keys, long *idx)
   n=rdi, sorted=rsi, q=rdx, keys=rcx, idx=r8
   call-id: 023655 */

    .text
    .globl  lower_bound
    .type   lower_bound, @function
    .p2align 4
lower_bound:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $56, %rsp

/* ---- stack frame ----
     0(%rsp) : S        = sorted
     8(%rsp) : A        = sorted + 8*(n-p)
    16(%rsp) : C        = sorted + 8*(p-1)
    24(%rsp) : PB       = 8*(p/2)
    32(%rsp) : keys_end = keys + 8*q
   -------------------- */

    mov     %rdi, %rax              # n
    mov     %rsi, %rbx              # sorted
    mov     %r8,  %r9               # idx
    mov     %rcx, %rsi              # keys cursor

    bsr     %rax, %rcx              # floor(log2 n)   (n >= 1)
    mov     $1, %r8
    shl     %cl, %r8                # p = 1 << floor(log2 n)

    mov     %rbx, 0(%rsp)           # S
    lea     -8(%rbx,%r8,8), %r10
    mov     %r10, 16(%rsp)          # C = &sorted[p-1]
    mov     %rax, %r10
    sub     %r8,  %r10              # n - p
    lea     (%rbx,%r10,8), %r10
    mov     %r10, 8(%rsp)           # A = &sorted[n-p]
    lea     0(,%r8,4), %r10         # 8*(p/2) = 4*p
    mov     %r10, 24(%rsp)          # PB
    lea     (%rsi,%rdx,8), %r10
    mov     %r10, 32(%rsp)          # keys_end
    mov     %r9,  %rdi              # idx cursor

/* =================== main loop: 4 keys at a time =================== */
    .p2align 4
.Lmain:
    mov     %rsi, %r11
    add     $32, %r11
    cmp     32(%rsp), %r11
    ja      .Ltail                  # fewer than 4 keys left

    mov     0(%rsi),  %r8           # k0
    mov     8(%rsi),  %r9           # k1
    mov     16(%rsi), %r10          # k2
    mov     24(%rsi), %r11          # k3

    mov     0(%rsp), %rax           # p0 = S
    mov     %rax, %rbx              # p1
    mov     %rax, %rcx              # p2
    mov     %rax, %rdx              # p3

    mov     8(%rsp),  %r12          # A
    mov     16(%rsp), %r13          # C
    cmp     %r8,  (%r13)
    cmovl   %r12, %rax
    cmp     %r9,  (%r13)
    cmovl   %r12, %rbx
    cmp     %r10, (%r13)
    cmovl   %r12, %rcx
    cmp     %r11, (%r13)
    cmovl   %r12, %rdx

    mov     24(%rsp), %rbp          # stepb = 8*(p/2)
    cmp     $8, %rbp
    jb      .Lfin4                  # p == 1 -> no halving steps

    .p2align 4
.Lloop4:
    lea     (%rax,%rbp,1), %r12
    lea     (%rbx,%rbp,1), %r13
    lea     (%rcx,%rbp,1), %r14
    lea     (%rdx,%rbp,1), %r15
    cmp     %r8,  -8(%r12)
    cmovl   %r12, %rax
    cmp     %r9,  -8(%r13)
    cmovl   %r13, %rbx
    cmp     %r10, -8(%r14)
    cmovl   %r14, %rcx
    cmp     %r11, -8(%r15)
    cmovl   %r15, %rdx
    shr     $1, %rbp
    cmp     $8, %rbp
    jae     .Lloop4

.Lfin4:
    lea     8(%rax), %r12
    lea     8(%rbx), %r13
    lea     8(%rcx), %r14
    lea     8(%rdx), %r15
    cmp     %r8,  (%rax)
    cmovl   %r12, %rax
    cmp     %r9,  (%rbx)
    cmovl   %r13, %rbx
    cmp     %r10, (%rcx)
    cmovl   %r14, %rcx
    cmp     %r11, (%rdx)
    cmovl   %r15, %rdx

    mov     0(%rsp), %r12           # S
    sub     %r12, %rax
    sub     %r12, %rbx
    sub     %r12, %rcx
    sub     %r12, %rdx
    shr     $3, %rax
    shr     $3, %rbx
    shr     $3, %rcx
    shr     $3, %rdx
    mov     %rax, 0(%rdi)
    mov     %rbx, 8(%rdi)
    mov     %rcx, 16(%rdi)
    mov     %rdx, 24(%rdi)

    add     $32, %rsi
    add     $32, %rdi
    jmp     .Lmain

/* =================== tail: one key at a time =================== */
    .p2align 4
.Ltail:
    cmp     32(%rsp), %rsi
    jae     .Ldone

    mov     (%rsi), %r8             # key
    mov     0(%rsp),  %rax          # pos = S
    mov     8(%rsp),  %r12          # A
    mov     16(%rsp), %r13          # C
    cmp     %r8,  (%r13)
    cmovl   %r12, %rax

    mov     24(%rsp), %rbp
    cmp     $8, %rbp
    jb      .Lfin1

    .p2align 4
.Lloop1:
    lea     (%rax,%rbp,1), %r12
    cmp     %r8,  -8(%r12)
    cmovl   %r12, %rax
    shr     $1, %rbp
    cmp     $8, %rbp
    jae     .Lloop1

.Lfin1:
    lea     8(%rax), %r12
    cmp     %r8,  (%rax)
    cmovl   %r12, %rax
    sub     0(%rsp), %rax
    shr     $3, %rax
    mov     %rax, (%rdi)

    add     $8, %rsi
    add     $8, %rdi
    jmp     .Ltail

.Ldone:
    add     $56, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size   lower_bound, .-lower_bound

    .section .note.GNU-stack,"",@progbits
