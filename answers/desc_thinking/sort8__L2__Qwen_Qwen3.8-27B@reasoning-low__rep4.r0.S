    .globl sort8
    .type sort8, @function

.macro cswap r1, r2
    cmp \r1, \r2
    mov r12, \r1
    cmovg \r1, \r2
    cmovg \r2, r12
.endm

sort8:
    push r13
    lea rdi, [rsi + rdi*8]        /* rdi = end pointer */

.Lloop:
    mov rax, [rsi]
    mov rcx, [rsi+8]
    mov rdx, [rsi+16]
    mov r8,  [rsi+24]
    mov r9,  [rsi+32]
    mov r10, [rsi+40]
    mov r11, [rsi+48]
    mov r13, [rsi+56]

    /* Sorting network: 19 comparators for 8 elements
       Stage 1: (0,1) (2,3) (4,5) (6,7)
       Stage 2: (0,2) (1,3) (4,6) (5,7)
       Stage 3: (1,2) (5,6)
       Stage 4: (0,4) (1,5) (2,6) (3,7)
       Stage 5: (1,4) (3,5) (2,6)
       Stage 6: (2,3) (4,5)
    */

    cswap rax, rcx      /* (0,1) */
    cswap rdx, r8       /* (2,3) */
    cswap r9, r10       /* (4,5) */
    cswap r11, r13      /* (6,7) */

    cswap rax, rdx      /* (0,2) */
    cswap rcx, r8       /* (1,3) */
    cswap r9, r11       /* (4,6) */
    cswap r10, r13      /* (5,7) */

    cswap rcx, rdx      /* (1,2) */
    cswap r10, r11      /* (5,6) */

    cswap rax, r9       /* (0,4) */
    cswap rcx, r10      /* (1,5) */
    cswap rdx, r11      /* (2,6) */
    cswap r8, r13       /* (3,7) */

    cswap rcx, r9       /* (1,4) */
    cswap r8, r10       /* (3,5) */
    cswap rdx, r11      /* (2,6) */

    cswap rdx, r8       /* (2,3) */
    cswap r9, r10       /* (4,5) */

    mov [rsi], rax
    mov [rsi+8], rcx
    mov [rsi+16], rdx
    mov [rsi+24], r8
    mov [rsi+32], r9
    mov [rsi+40], r10
    mov [rsi+48], r11
    mov [rsi+56], r13

    add rsi, 64
    cmp rsi, rdi
    jne .Lloop
    pop r13
    ret

.size sort8, .-sort8
