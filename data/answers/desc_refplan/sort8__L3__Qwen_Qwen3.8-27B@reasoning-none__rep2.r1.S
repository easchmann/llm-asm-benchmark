/* sort8: sort each consecutive group of 8 long elements in place */
/* void sort8(long n, long *a) */

    .globl sort8
    .type sort8, @function

sort8:
    /* rdi = n, rsi = a */
    /* number of groups = n / 8 */
    shr     rdi, 3              /* rdi = n >> 3 = number of 8-element groups */

    /* Check if there are any groups to sort */
    test    rdi, rdi
    je      .Ldone

.Louter:
    /* rsi points to current group of 8 elements */
    /* Load all 8 elements into registers for insertion sort */
    /* Elements: a[0] at rsi+0, a[1] at rsi+8, ..., a[7] at rsi+56 */
    
    mov     rax, [rsi+0]       /* a0 */
    mov     r8,  [rsi+8]       /* a1 */
    mov     rcx, [rsi+16]      /* a2 */
    mov     rdx, [rsi+24]      /* a3 */
    mov     r9,  [rsi+32]      /* a4 */
    mov     r10, [rsi+40]      /* a5 */
    mov     r11, [rsi+48]      /* a6 */
    mov     r12, [rsi+56]      /* a7 */

    /* Insertion sort on 8 elements in registers: rax, r8, rcx, rdx, r9, r10, r11, r12 */
    /* i=1: insert r8 into sorted {rax} */
    cmp     rax, r8            /* if a0 > a1, swap */
    jle     .Lskip1
    xchg    rax, r8
.Lskip1:

    /* i=2: insert rcx into sorted {rax, r8} */
    cmp     r8, rcx
    jle     .Lskip2a
    xchg    r8, rcx
.Lskip2a:
    cmp     rax, rcx
    jle     .Lskip2b
    xchg    rax, rcx
.Lskip2b:

    /* i=3: insert rdx into sorted {rax, r8, rcx} */
    cmp     rcx, rdx
    jle     .Lskip3a
    xchg    rcx, rdx
.Lskip3a:
    cmp     r8, rdx
    jle     .Lskip3b
    xchg    r8, rdx
.Lskip3b:
    cmp     rax, rdx
    jle     .Lskip3c
    xchg    rax, rdx
.Lskip3c:

    /* i=4: insert r9 into sorted {rax, r8, rcx, rdx} */
    cmp     rdx, r9
    jle     .Lskip4a
    xchg    rdx, r9
.Lskip4a:
    cmp     rcx, r9
    jle     .Lskip4b
    xchg    rcx, r9
.Lskip4b:
    cmp     r8, r9
    jle     .Lskip4c
    xchg    r8, r9
.Lskip4c:
    cmp     rax, r9
    jle     .Lskip4d
    xchg    rax, r9
.Lskip4d:

    /* i=5: insert r10 into sorted {rax, r8, rcx, rdx, r9} */
    cmp     r9, r10
    jle     .Lskip5a
    xchg    r9, r10
.Lskip5a:
    cmp     rdx, r10
    jle     .Lskip5b
    xchg    rdx, r10
.Lskip5b:
    cmp     rcx, r10
    jle     .Lskip5c
    xchg    rcx, r10
.Lskip5c:
    cmp     r8, r10
    jle     .Lskip5d
    xchg    r8, r10
.Lskip5d:
    cmp     rax, r10
    jle     .Lskip5e
    xchg    rax, r10
.Lskip5e:

    /* i=6: insert r11 into sorted {rax, r8, rcx, rdx, r9, r10} */
    cmp     r10, r11
    jle     .Lskip6a
    xchg    r10, r11
.Lskip6a:
    cmp     r9, r11
    jle     .Lskip6b
    xchg    r9, r11
.Lskip6b:
    cmp     rdx, r11
    jle     .Lskip6c
    xchg    rdx, r11
.Lskip6c:
    cmp     rcx, r11
    jle     .Lskip6d
    xchg    rcx, r11
.Lskip6d:
    cmp     r8, r11
    jle     .Lskip6e
    xchg    r8, r11
.Lskip6e:
    cmp     rax, r11
    jle     .Lskip6f
    xchg    rax, r11
.Lskip6f:

    /* i=7: insert r12 into sorted {rax, r8, rcx, rdx, r9, r10, r11} */
    cmp     r11, r12
    jle     .Lskip7a
    xchg    r11, r12
.Lskip7a:
    cmp     r10, r12
    jle     .Lskip7b
    xchg    r10, r12
.Lskip7b:
    cmp     r9, r12
    jle     .Lskip7c
    xchg    r9, r12
.Lskip7c:
    cmp     rdx, r12
    jle     .Lskip7d
    xchg    rdx, r12
.Lskip7d:
    cmp     rcx, r12
    jle     .Lskip7e
    xchg    rcx, r12
.Lskip7e:
    cmp     r8, r12
    jle     .Lskip7f
    xchg    r8, r12
.Lskip7f:
    cmp     rax, r12
    jle     .Lskip7g
    xchg    rax, r12
.Lskip7g:

    /* Store sorted elements back */
    mov     [rsi+0],  rax
    mov     [rsi+8],  r8
    mov     [rsi+16], rcx
    mov     [rsi+24], rdx
    mov     [rsi+32], r9
    mov     [rsi+40], r10
    mov     [rsi+48], r11
    mov     [rsi+56], r12

    /* Advance to next group */
    add     rsi, 64
    dec     rdi
    jne     .Louter

.Ldone:
    ret
