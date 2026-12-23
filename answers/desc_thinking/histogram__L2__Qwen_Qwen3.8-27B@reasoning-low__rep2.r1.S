    .code64
    .text
    .globl histogram
    .type histogram, @function

histogram:
    push rbx
    push r12
    push r13
    push r14
    push r15

    /* Save arguments in callee-saved registers */
    mov r12, rdi     /* r12 = n */
    mov r13, rsi     /* r13 = data pointer */
    mov r14, rcx     /* r14 = hist pointer */

    /* Zero out hist: nbins qwords */
    mov rcx, rdx
    mov rdi, r14
    xor eax, eax
    rep stosq

    /* Split n into groups-of-4 and remainder */
    mov r15, r12
    and r15, $3      /* r15 = n mod 4 */
    sub r12, r15     /* r12 = n & ~3 */

    /* Main loop: process 4 elements per iteration */
.Lmain_loop:
    test r12, r12
    jz .Ltail

    /* Load 4 data values */
    mov rax, [r13]
    mov rbx, [r13+8]
    mov r8,  [r13+16]
    mov r9,  [r13+24]

    /* hist[data[i]]++ for each */
    mov r10, [r14 + rax*8]
    inc r10
    mov [r14 + rax*8], r10

    mov r10, [r14 + rbx*8]
    inc r10
    mov [r14 + rbx*8], r10

    mov r10, [r14 + r8*8]
    inc r10
    mov [r14 + r8*8], r10

    mov r10, [r14 + r9*8]
    inc r10
    mov [r14 + r9*8], r10

    add r13, $32
    sub r12, $4
    jmp .Lmain_loop

    /* Handle remaining 0-3 elements */
.Ltail:
    test r15, r15
    jz .Ldone

    mov rax, [r13]
    mov r10, [r14 + rax*8]
    inc r10
    mov [r14 + rax*8], r10
    add r13, $8
    dec r15
    jmp .Ltail

.Ldone:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

    .size histogram, .-histogram
