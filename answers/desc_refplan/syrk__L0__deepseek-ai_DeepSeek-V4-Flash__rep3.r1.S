.globl syrk
.text

syrk:
    pushq %rbx
    pushq %r12
    pushq %r13

    /* rbx = m & ~3 (vector count) */
    movq %rsi, %rbx
    andq $-4, %rbx

    /* r12 = m (saved) */
    movq %rsi, %r12

    /* r13 = n (saved) */
    movq %rdi, %r13

    /* r9 = C pointer (row-major) */
    movq %rdx, %r9

    /* r8 = A pointer */
    movq %rcx, %r8

    /* rdx = i = 0 */
    xorl %edx, %edx

.Lrow_loop:
    cmpq %r13, %rdx
    jge .Ldone

    /* r10 = A (row 0) */
    movq %rcx, %r10

    /* r11 = j = 0 */
    xorl %r11d, %r11d

.Lcol_loop:
    cmpq %rdx, %r11
    jg .Lnext_row

    /* ymm2 = 0 accumulator */
    vxorpd %ymm2, %ymm2, %ymm2

    /* k = 0 */
    xorl %eax, %eax

    /* vector loop */
    cmpq %rbx, %rax
    jge .Lvec_done

.Lvec_loop:
    vmovupd (%r8,%rax,8), %ymm3
    vmulpd (%r10,%rax,8), %ymm3, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    addq $4, %rax
    cmpq %rbx, %rax
    jl .Lvec_loop

.Lvec_done:
    /* horizontal sum of ymm2 → xmm2 */
    vextractf128 $1, %ymm2, %xmm3
    vaddpd %xmm3, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm3
    vaddpd %xmm3, %xmm2, %xmm2
    vmovapd %xmm2, %xmm3
    vshufpd $1, %xmm2, %xmm2, %xmm3
    vaddpd %xmm3, %xmm2, %xmm2

    /* scalar tail */
.Ltail:
    cmpq %r12, %rax
    jge .Ltail_done
    vmovsd (%r8,%rax,8), %xmm3
    vmulsd (%r10,%rax,8), %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    incq %rax
    jmp .Ltail

.Ltail_done:
    /* C[i][j] = beta * C[i][j] + alpha * dot */
    vmovsd (%r9,%r11,8), %xmm3
    vmulsd %xmm1, %xmm3, %xmm3
    vmulsd %xmm0, %xmm2, %xmm2
    vaddsd %xmm2, %xmm3, %xmm3
    vmovsd %xmm3, (%r9,%r11,8)

    /* next j: r10 += m */
    addq %r12, %r10
    incq %r11
    jmp .Lcol_loop

.Lnext_row:
    /* r9 += 8*n */
    imulq $8, %r13, %rax
    addq %rax, %r9
    /* r8 += 8*m */
    imulq $8, %r12, %rax
    addq %rax, %r8
    incq %rdx
    jmp .Lrow_loop

.Ldone:
    popq %r13
    popq %r12
    popq %rbx
    vzeroupper
    ret
