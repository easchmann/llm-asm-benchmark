    .text
    .globl atax
    .type atax, @function

atax:
    # void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
    # Args: m=rdi, n=rsi, A=rdx, x=rcx, y=r8, tmp=r9
    # Save args to callee-saved registers
    mov     r12, rdx      # r12 = A
    mov     r13, rcx      # r13 = x
    mov     r14, r8       # r14 = y
    mov     r15, r9       # r15 = tmp
    mov     r10, rdi      # r10 = m
    mov     r11, rsi      # r11 = n

    # Clear y: y[0..n-1] = 0
    test    r11, r11
    jle     .Lphase1
    vxorpd  xmm0, xmm0, xmm0
    lea     rbx, [r14]
    mov     rcx, r11
.Lclear_loop:
    vmovsd  (rbx), xmm0
    add     rbx, 8
    dec     rcx
    jnz     .Lclear_loop

.Lphase1:
    # tmp[i] = dot(A[i], x) for i in 0..m-1
    test    r10, r10
    jle     .Lphase2
    lea     rdx, [r12]    # rdx = &A[0] (current row start)
    lea     r9, [r15]     # r9 = &tmp[0]

.Lrow_loop:
    lea     rax, [r13]    # rax = &x[0]
    vxorpd  xmm0, xmm0, xmm0
    mov     rcx, r11
.Ldot_inner:
    vmovsd  xmm1, (rdx)
    vmovsd  xmm2, (rax)
    vmulsd  xmm1, xmm1, xmm2
    vaddsd  xmm0, xmm0, xmm1
    add     rdx, 8
    add     rax, 8
    dec     rcx
    jnz     .Ldot_inner
    vmovsd  (r9), xmm0
    # Advance to next row: rdx += n*8
    mov     rax, r11
    shl     rax, 3
    add     rdx, rax
    add     r9, 8
    dec     r10
    jnz     .Lrow_loop

.Lphase2:
    # y[j] = sum_i A[i*n+j] * tmp[i] for j in 0..n-1
    test    r11, r11
    jle     .Lcleanup
    mov     rcx, r11      # rcx = j
    lea     rsi, [r14]    # rsi = &y[0]
    # Precompute n*8
    mov     rax, r11
    shl     rax, 3
    mov     r8, rax       # r8 = n*8 (stride for column access)

.Lcol_loop:
    vxorpd  xmm0, xmm0, xmm0
    lea     rdx, [r12]    # rdx = &A[0]
    # Offset for column j: j*8
    lea     rdx, [rdx + rcx*8]
    lea     r9, [r15]     # r9 = &tmp[0]
    mov     rbx, r10      # rbx = i = 0..m-1
.Ltrans_inner:
    vmovsd  xmm1, (rdx)
    vmovsd  xmm2, (r9)
    vmulsd  xmm1, xmm1, xmm2
    vaddsd  xmm0, xmm0, xmm1
    add     rdx, r8       # rdx += n*8
    add     r9, 8
    dec     rbx
    jnz     .Ltrans_inner
    vmovsd  (rsi), xmm0
    add     rsi, 8
    dec     rcx
    jnz     .Lcol_loop

.Lcleanup:
    vzeroupper
    ret

    .section .note.GNU-stack, "", @progbits
