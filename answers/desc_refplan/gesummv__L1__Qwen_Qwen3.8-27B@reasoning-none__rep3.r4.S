    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    # rdi=n, rsi=A, rdx=B, rcx=tmp, r8=x, r9=y, xmm0=alpha, xmm1=beta
    # Save callee-saved registers we might clobber
    push    r12
    push    r13
    push    r14
    push    r15
    push    r10
    push    r11
    push    rax

    mov     r12, rdi        # n
    mov     r13, rsi        # A row pointer
    mov     r14, rdx        # B row pointer
    mov     r15, rcx        # tmp
    # r8 = x, r9 = y

    # row stride in bytes = n*8
    mov     r10, rdi
    shl     r10, 3

    # vec_count = n & -4
    mov     r11, rdi
    and     r11, -4

    xor     r11, r11        # will use for j? No, let's use separate registers
    # Let's re-think register allocation to avoid conflicts and simplify
    # r12 = n
    # r13 = A current row ptr
    # r14 = B current row ptr
    # r15 = tmp ptr
    # r8  = x ptr
    # r9  = y ptr
    # xmm0 = alpha
    # xmm1 = beta
    # r10 = row stride
    # r11 = vec_n (n & -4)
    # rax = i (row index)
    # rbx = j (col index) -- wait, rbx is not guaranteed to be preserved, but we can use it as temp
    # Actually, let's use standard regs.

    # Restart register allocation:
    # rdi = n
    # rsi = A
    # rdx = B
    # rcx = tmp
    # r8 = x
    # r9 = y
    # xmm0 = alpha
    # xmm1 = beta

    # Save callee-saved if we use them. Let's use r12, r13, r14, r15, r10, r11, r12.
    # Actually, System V: rbp, rbx, r12-r15 are callee-saved.
    # Let's use r12 for n, r13 for A, r14 for B, r15 for tmp.
    # r10 for stride, r11 for vec_n.
    # rax for i, rbx for j.

    mov     r12, rdi        # n
    mov     r13, rsi        # A
    mov     r14, rdx        # B
    mov     r15, rcx        # tmp
    # r8 = x, r9 = y

    mov     r10, rdi
    shl     r10, 3          # stride = n*8

    mov     r11, rdi
    and     r11, -4         # vec_n

    xor     rax, rax        # i = 0

.row_loop:
    cmp     rax, r12
    jge     .done

    # Initialize accumulators
    vxorps  ymm0, ymm0, ymm0  # ymm0 = A sum
    vxorps  ymm1, ymm1, ymm1  # ymm1 = B sum

    xor     rbx, rbx        # j = 0

.vec_loop:
    cmp     rbx, r11
    jge     .scalar

    # Load x[j..j+3]
    vmovupd ymm2, [r8+rbx*8]

    # A[i][j..j+3] * x[j..j+3]
    vmulpd  ymm3, [r13+rbx*8], ymm2
    vaddpd  ymm0, ymm0, ymm3

    # B[i][j..j+3] * x[j..j+3]
    vmulpd  ymm3, [r14+rbx*8], ymm2
    vaddpd  ymm1, ymm1, ymm3

    add     rbx, 4
    jmp     .vec_loop

.scalar:
    # Handle remaining scalar elements
.sloop:
    cmp     rbx, r12
    jge     .reduce

    # A_sum += A[i][j] * x[j]
    vmulsd  xmm2, [r13+rbx*8], [r8+rbx*8]
    vaddsd  ymm0, ymm0, xmm2

    # B_sum += B[i][j] * x[j]
    vmulsd  xmm2, [r14+rbx*8], [r8+rbx*8]
    vaddsd  ymm1, ymm1, xmm2

    inc     rbx
    jmp     .sloop

.reduce:
    # Reduce ymm0 (A sum) to scalar in xmm0? No, xmm0 is alpha.
    # Let's use xmm2 and xmm3 for reductions to avoid clobbering alpha/beta if possible,
    # or just use temporary XMMs since we don't need alpha/beta until the end.
    # Actually, we need alpha (xmm0) and beta (xmm1) at the end.
    # So we should not clobber them.
    
    # Reduce ymm0:
    # ymm0 = [a0, a1, a2, a3]
    vmovapd  xmm2, ymm0          # xmm2 = [a0, a1]
    vextractf128 xmm3, ymm0, 1   # xmm3 = [a2, a3]
    vaddpd   xmm2, xmm2, xmm3    # xmm2 = [a0+a2, a1+a3]
    # Now sum the two halves of xmm2
    vpermilpd 0x01, xmm3, xmm2   # xmm3 = [a1+a3, a0+a2]
    vaddsd   xmm2, xmm2, xmm3    # xmm2[0] = total A sum

    # Reduce ymm1 (B sum):
    vmovapd  xmm4, ymm1
    vextractf128 xmm5, ymm1, 1
    vaddpd   xmm4, xmm4, xmm5
    vpermilpd 0x01, xmm5, xmm4
    vaddsd   xmm4, xmm4, xmm5    # xmm4[0] = total B sum

    # xmm2 = A sum, xmm4 = B sum
    # tmp[i] = A sum
    movsd   [r15+rax*8], xmm2

    # y[i] = alpha * A_sum + beta * B_sum
    # alpha is in xmm0, beta is in xmm1
    vmulsd  xmm6, xmm2, xmm0     # alpha * A_sum
    vmulsd  xmm7, xmm4, xmm1     # beta * B_sum
    vaddsd  xmm6, xmm6, xmm7     # result

    movsd   [r9+rax*8], xmm6

    # Advance pointers
    add     r13, r10
    add     r14, r10
    inc     rax
    jmp     .row_loop

.done:
    vzeroupper
    pop     rax
    pop     r11
    pop     r10
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    ret

    .size gesummv, .-gesummv
