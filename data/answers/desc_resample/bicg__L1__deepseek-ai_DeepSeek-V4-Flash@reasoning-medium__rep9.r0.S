/* call-id: 566018 */

    .text
    .globl bicg
bicg:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    /* r is the 7th argument, stored at 8(%rsp) originally.
       After 6 pushes it is at 56(%rsp). */
    mov 56(%rsp), %r15

    mov %rdi, %r12          /* m = rdi */
    mov %rsi, %r13          /* n = rsi */
    mov %r9, %r14           /* p = r9 */

    /* save base pointer of s in rbp */
    mov %rcx, %rbp

    /* ---- zero all elements of s ---- */
    vxorps %ymm0, %ymm0, %ymm0
    mov %rcx, %rax
    mov %r12, %rbx          /* count = m */

    cmp $4, %rbx
    jl .Lzero_tail
.Lzero_loop:
    vmovupd %ymm0, (%rax)
    add $32, %rax
    sub $4, %rbx
    cmp $4, %rbx
    jge .Lzero_loop
.Lzero_tail:
    test %rbx, %rbx
    je .Lzero_done
.Lzero_tail_loop:
    movsd %xmm0, (%rax)
    add $8, %rax
    dec %rbx
    jnz .Lzero_tail_loop
.Lzero_done:

    /* ---- main row loop ---- */
    xor %ebx, %ebx          /* i = 0 */
.Lrow_loop:
    cmp %r13, %rbx          /* i < n ? */
    jge .Lend

    /* setup per‑row pointers */
    mov %rdx, %r11          /* current A row */
    mov %r14, %rsi          /* p */
    mov %rbp, %r9           /* s */

    /* dot product accumulator */
    vxorps %ymm0, %ymm0, %ymm0

    /* broadcast r[i] */
    vbroadcastsd (%r15), %ymm5

    /* j counter = m */
    mov %r12, %r10

    cmp $4, %r10
    jl .Lrow_tail

.Lrow_block_loop:
    vmovupd (%r11), %ymm1
    vmovupd (%rsi), %ymm2
    vmulpd %ymm2, %ymm1, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0

    vmovupd (%r9), %ymm4
    vmulpd %ymm5, %ymm1, %ymm6
    vaddpd %ymm6, %ymm4, %ymm4
    vmovupd %ymm4, (%r9)

    add $32, %r11
    add $32, %rsi
    add $32, %r9
    sub $4, %r10
    cmp $4, %r10
    jge .Lrow_block_loop

.Lrow_tail:
    test %r10, %r10
    je .Lrow_tail_done
.Lrow_tail_loop:
    vmovsd (%r11), %xmm1
    vmovsd (%rsi), %xmm2
    vmulsd %xmm2, %xmm1, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0

    vmovsd (%r9), %xmm3
    vmulsd %xmm5, %xmm1, %xmm4
    vaddsd %xmm3, %xmm4, %xmm4
    vmovsd %xmm4, (%r9)

    add $8, %r11
    add $8, %rsi
    add $8, %r9
    dec %r10
    jnz .Lrow_tail_loop
.Lrow_tail_done:

    /* horizontal sum of ymm0 -> q[i] */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, (%r8)
    add $8, %r8

    /* A pointer += m*8 */
    mov %r12, %rax
    shl $3, %rax
    add %rax, %rdx

    /* r pointer += 8 */
    add $8, %r15

    inc %rbx
    jmp .Lrow_loop

.Lend:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
