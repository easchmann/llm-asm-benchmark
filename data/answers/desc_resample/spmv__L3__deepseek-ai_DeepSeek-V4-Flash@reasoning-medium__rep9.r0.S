/* spmv: y = A * x, where A is in CSR format */
    .text
    .globl spmv
spmv:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15

    mov r12, rdi             /* nrows */
    mov r13, rdx             /* rowptr */
    mov r14, rcx             /* col */
    mov r15, r8              /* val */
    mov rbx, r9              /* x */
    mov r11, [rbp+16]        /* y */

    xor r10, r10             /* i = 0 */
.Lloop_rows:
    cmp r10, r12
    jge .Ldone

    /* start = rowptr[i], end = rowptr[i+1] */
    mov rax, [r13 + r10*8]
    mov rdx, [r13 + r10*8 + 8]

    pxor xmm0, xmm0          /* sum = 0.0 */
    mov rcx, rax             /* j = start */

.Lloop_nz:
    cmp rcx, rdx
    jge .Ldone_row

    /* Column index and vector x value */
    mov rsi, [r14 + rcx*8]
    movsd xmm1, [rbx + rsi*8]

    /* Multiply by value and accumulate */
    mulsd xmm1, [r15 + rcx*8]
    addsd xmm0, xmm1

    inc rcx
    jmp .Lloop_nz

.Ldone_row:
    movsd [r11 + r10*8], xmm0 /* y[i] = sum */
    inc r10
    jmp .Lloop_rows

.Ldone:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
