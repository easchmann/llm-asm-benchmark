	.text
	.globl gesummv
	.type gesummv, @function

gesummv:
    # rdi=n, rsi=A, rdx=B, rcx=tmp, r8=x, r9=y, xmm0=alpha, xmm1=beta
    # Save caller-saved registers we will clobber
    push    rbp
    push    r12
    push    r13
    push    r14
    push    r15
    push    r10
    push    rax
    push    rdx

    mov     r12, rdi        # n
    mov     rbp, rsi        # A row pointer
    mov     r13, rdx        # B row pointer
    mov     r14, rcx        # tmp
    mov     r15, r8         # x
    # r9 = y

    # row stride in bytes = n*8
    mov     r10, rdi
    shl     r10, 3

    # vec_count = n & -4
    mov     rax, rdi
    and     rax, -4

    xor     rcx, rcx        # i = 0

.row_loop:
    cmp     rcx, r12
    jge     .done

    vxorps  ymm2, ymm2, ymm2
    vxorps  ymm3, ymm3, ymm3

    xor     rdx, rdx        # j = 0

.vec_loop:
    cmp     rdx, rax
    jge     .scalar

    vmovupd ymm4, [r15+rdx*8]
    vmulpd  ymm5, [rbp+rdx*8], ymm4
    vaddpd  ymm2, ymm2, ymm5
    vmulpd  ymm5, [r13+rdx*8], ymm4
    vaddpd  ymm3, ymm3, ymm5
    add     rdx, 4
    jmp     .vec_loop

.scalar:
    # Add remaining scalar terms into ymm2 and ymm3 low elements
.sloop:
    cmp     rdx, r12
    jge     .reduce

    vmulsd  xmm4, [rbp+rdx*8], [r15+rdx*8]
    vaddsd  ymm2, ymm2, xmm4
    vmulsd  xmm4, [r13+rdx*8], [r15+rdx*8]
    vaddsd  ymm3, ymm3, xmm4
    inc     rdx
    jmp     .sloop

.reduce:
    # Reduce ymm2: [a0,a1,a2,a3] -> scalar
    vmovapd  xmm5, ymm2            # [a0,a1]
    vextractf128 xmm6, ymm2, 1     # [a2,a3]
    vaddpd   xmm5, xmm5, xmm6      # [a0+a2, a1+a3]
    vpermilpd 0x01, xmm6, xmm5     # xmm6 = [a1+a3, a0+a2]
    vaddsd   xmm5, xmm5, xmm6      # xmm5[0] = (a0+a2)+(a1+a3) = full sum

    # Same for ymm3
    vmovapd  xmm6, ymm3
    vextractf128 xmm7, ymm3, 1
    vaddpd   xmm6, xmm6, xmm7
    vpermilpd 0x01, xmm7, xmm6
    vaddsd   xmm6, xmm6, xmm7

    # xmm5 = A sum, xmm6 = B sum
    # tmp[i] = A sum
    movsd   [r14+rcx*8], xmm5

    # y[i] = alpha*A + beta*B
    vmulsd  xmm7, xmm5, xmm0       # alpha * A
    vmulsd  xmm6, xmm6, xmm1       # beta * B
    vaddsd  xmm7, xmm7, xmm6       # result

    movsd   [r9+rcx*8], xmm7

    # Advance
    add     rbp, r10
    add     r13, r10
    inc     rcx
    jmp     .row_loop

.done:
    vzeroupper
    pop     rdx
    pop     rax
    pop     r10
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbp
    ret

	.size gesummv, .-gesummv
