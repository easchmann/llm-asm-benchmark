    .text
    .globl sort8
    .type sort8, @function

# void sort8(long n, long *a)
#   rdi = n, rsi = a

sort8:
    push    rbp
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15
    push    r8                      # pad to keep align style (optional; not needed but harmless)

    mov     rcx, rdi                # rcx = n
    mov     r9,  rsi                # r9  = a
    xor     eax, eax                # g = 0

.Lloop:
    cmp     rax, rcx
    jge     .Ldone

    lea     r10, [r9 + rax*8]       # v = a + g

    # load 8 longs into GPRs
    mov     rbp, [r10 + 0*8]        # v0
    mov     rbx, [r10 + 1*8]        # v1
    mov     r12, [r10 + 2*8]        # v2
    mov     r13, [r10 + 3*8]        # v3
    mov     r14, [r10 + 4*8]        # v4
    mov     r15, [r10 + 5*8]        # v5
    mov     r8,  [r10 + 6*8]        # v6
    mov     rdi, [r10 + 7*8]        # v7 (rdi free now; it was copied)

    # Swap(a,b): if a > b then swap
    # macro-ish sequence expanded

    # (0,1)
    mov     rsi, rbp                # lo = v0
    cmp     rsi, rbx
    jle     1f
    xchg    rsi, rbx
1:  mov     rbp, rsi
    # (2,3)
    mov     rsi, r12
    cmp     rsi, r13
    jle     2f
    xchg    rsi, r13
2:  mov     r12, rsi
    # (4,5)
    mov     rsi, r14
    cmp     rsi, r15
    jle     3f
    xchg    rsi, r15
3:  mov     r14, rsi
    # (6,7)
    mov     rsi, r8
    cmp     rsi, rdi
    jle     4f
    xchg    rsi, rdi
4:  mov     r8, rsi
    # (0,2)
    mov     rsi, rbp
    cmp     rsi, r12
    jle     5f
    xchg    rsi, r12
5:  mov     rbp, rsi
    # (1,3)
    mov     rsi, rbx
    cmp     rsi, r13
    jle     6f
    xchg    rsi, r13
6:  mov     rbx, rsi
    # (4,6)
    mov     rsi, r14
    cmp     rsi, r8
    jle     7f
    xchg    rsi, r8
7:  mov     r14, rsi
    # (5,7)
    mov     rsi, r15
    cmp     rsi, rdi
    jle     8f
    xchg    rsi, rdi
8:  mov     r15, rsi
    # (1,2)
    mov     rsi, rbx
    cmp     rsi, r12
    jle     9f
    xchg    rsi, r12
9:  mov     rbx, rsi
    # (5,6)
    mov     rsi, r15
    cmp     rsi, r8
    jle     10f
    xchg    rsi, r8
10: mov     r15, rsi
    # (0,4)
    mov     rsi, rbp
    cmp     rsi, r14
    jle     11f
    xchg    rsi, r14
11: mov     rbp, rsi
    # (3,7)
    mov     rsi, r13
    cmp     rsi, rdi
    jle     12f
    xchg    rsi, rdi
12: mov     r13, rsi
    # (1,5)
    mov     rsi, rbx
    cmp     rsi, r15
    jle     13f
    xchg    rsi, r15
13: mov     rbx, rsi
    # (2,6)
    mov     rsi, r12
    cmp     rsi, r8
    jle     14f
    xchg    rsi, r8
14: mov     r12, rsi
    # (1,4)
    mov     rsi, rbx
    cmp     rsi, r14
    jle     15f
    xchg    rsi, r14
15: mov     rbx, rsi
    # (3,6)
    mov     rsi, r13
    cmp     rsi, r8
    jle     16f
    xchg    rsi, r8
16: mov     r13, rsi
    # (2,4)
    mov     rsi, r12
    cmp     rsi, r14
    jle     17f
    xchg    rsi, r14
17: mov     r12, rsi
    # (3,5)
    mov     rsi, r13
    cmp     rsi, r15
    jle     18f
    xchg    rsi, r15
18: mov     r13, rsi
    # (3,4)
    mov     rsi, r13
    cmp     rsi, r14
    jle     19f
    xchg    rsi, r14
19: mov     r13, rsi

    # store back
    mov     [r10 + 0*8], rbp
    mov     [r10 + 1*8], rbx
    mov     [r10 + 2*8], r12
    mov     [r10 + 3*8], r13
    mov     [r10 + 4*8], r14
    mov     [r10 + 5*8], r15
    mov     [r10 + 6*8], r8
    mov     [r10 + 7*8], rdi

    add     rax, 8
    jmp     .Lloop

.Ldone:
    pop     r8
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    pop     rbp
    ret

    .size sort8, .-sort8
