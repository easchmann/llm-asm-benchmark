.text
.globl syrk
.type syrk, @function
.size syrk, .-syrk

syrk:
    # void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
    # rdi=n, rsi=m, xmm0=alpha, xmm1=beta, rdx=C, rcx=A

    push   rbp
    push   rbx
    push   r12
    push   r13
    push   r14
    push   r15

    mov    r12, rdi          # r12 = n
    mov    r13, rsi          # r13 = m
    mov    r14, rdx          # r14 = C
    mov    r15, rcx          # r15 = A

    # Broadcast alpha and beta to YMM registers
    vbroadcastsd ymm5, xmm0  # ymm5 = [alpha, alpha, alpha, alpha]
    vbroadcastsd ymm6, xmm1  # ymm6 = [beta, beta, beta, beta]

    # Save alpha as scalar for the final multiply
    movsd  xmm4, xmm0        # xmm4 = alpha

    # Outer loop: i = 0 to n-1
    xor    r8d, r8d
.Li:
    # r8 = i

    # Compute &C[i*n]
    mov    rax, r8
    imul   rax, r12
    shl    rax, 3
    lea    r10, [r14 + rax]  # r10 = &C[i*n]

    # --- Scale C[i][0..i] by beta ---
    lea    rax, [r8 + 1]     # count = i+1
    mov    rbx, r10          # rbx = pointer into C row i

.Lscale_vec:
    cmp    rax, 8
    jb     .Lscale_tail
    vmovupd ymm0, [rbx]
    vmulpd  ymm0, ymm6, ymm0
    vmovupd [rbx], ymm0
    add    rbx, 64
    sub    rax, 8
    jmp    .Lscale_vec
.Lscale_tail:
    test   rax, rax
    jz     .Lscale_done
.Lscale_tail_loop:
    vmulsd xmm0, [rbx], xmm1
    vmovsd [rbx], xmm0
    add    rbx, 8
    dec    rax
    jnz    .Lscale_tail_loop
.Lscale_done:

    # Compute &A[i*m]
    mov    rax, r8
    imul   rax, r13
    shl    rax, 3
    lea    r10, [r15 + rax]  # r10 = &A[i*m]

    # Set up A row pointer for j=0
    mov    r11, r15          # r11 = &A[0*m]

    # --- Inner loop: j = 0 to i ---
    xor    r9d, r9d
.Lj:
    # r9 = j, r11 = &A[j*m], r10 = &A[i*m]

    # Compute dot(A[i,:], A[j,:])
    vxorpd ymm2, ymm2, ymm2  # ymm2 = 0
    xor    rbx, rbx          # k = 0

.Lk_loop:
    cmp    rbx, r13
    jae    .Lk_done
    lea    rax, [rbx + 8]
    cmp    rax, r13
    ja     .Lk_tail
    vmovupd ymm3, [r10 + rbx*8]
    vmovupd ymm4, [r11 + rbx*8]
    vfmadd231pd ymm3, ymm4, ymm2
    add    rbx, 8
    jmp    .Lk_loop
.Lk_tail:
.Lk_tail_loop:
    vmovsd  xmm5, [r10 + rbx*8]
    vfmadd231sd xmm5, [r11 + rbx*8], xmm2
    inc    rbx
    cmp    rbx, r13
    jb     .Lk_tail_loop
.Lk_done:

    # Horizontal sum of ymm2 into xmm0
    vextractf128 xmm0, ymm2, 1
    vaddpd     xmm0, ymm2, xmm0       # xmm0 = [e0+e2, e1+e3]
    vunpckhpd  xmm1, xmm0, xmm0      # xmm1 = [e1+e3, e1+e3]
    vaddsd     xmm0, xmm0, xmm1      # xmm0[63:0] = total sum

    # C[i*n + j] += alpha * dot
    mov    rax, r8
    imul   rax, r12
    add    rax, r9
    shl    rax, 3
    lea    rax, [r14 + rax]          # rax = &C[i*n + j]

    vmulsd xmm0, xmm0, xmm4          # alpha * dot
    vaddsd xmm0, [rax], xmm0         # C[i*n+j] + alpha*dot
    vmovsd [rax], xmm0

    # Next j
    inc    r9
    lea    r11, [r11 + r13*8]        # advance to next A row
    cmp    r9, r8
    jle    .Lj

    # Next i
    inc    r8
    cmp    r8, r12
    jb     .Li

    vzeroupper
    pop    r15
    pop    r14
    pop    r13
    pop    r12
    pop    rbx
    pop    rbp
    ret
