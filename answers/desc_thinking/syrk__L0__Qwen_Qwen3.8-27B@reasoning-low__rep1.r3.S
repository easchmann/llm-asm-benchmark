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
    subq   $16, %rsp
    movdqu %xmm6, (%rsp)

    mov    r12, rdi
    mov    r13, rsi
    mov    r14, rdx
    mov    r15, rcx

    movsd  xmm4, xmm0
    vbroadcastsd ymm6, xmm1

    xor    r8d, r8d
.Louter:
    # r8 = i

    # r10 = &C[i*n]
    mov    rax, r8
    imul   rax, r12
    shl    rax, 3
    lea    r10, [r14 + rax]

    # --- Scale C[i][0..i] by beta ---
    lea    rcx, [r8 + 1]
    mov    rax, r10

.Lscale_vec:
    cmp    rcx, 8
    jb     .Lscale_tail
    vmovupd ymm0, [rax]
    vmulpd  ymm0, ymm6, ymm0
    vmovupd [rax], ymm0
    add    rax, 64
    sub    rcx, 8
    cmp    rcx, 8
    jae    .Lscale_vec
.Lscale_tail:
    test   rcx, rcx
    jz     .Lscale_done
.Lscale_tail_loop:
    vmovsd xmm0, [rax]
    vmulsd xmm1, xmm0
    vmovsd [rax], xmm0
    add    rax, 8
    dec    rcx
    jnz    .Lscale_tail_loop
.Lscale_done:

    # r10 = &A[i*m]
    mov    rax, r8
    imul   rax, r13
    shl    rax, 3
    lea    r10, [r15 + rax]

    mov    r11, r15

    # --- j loop: j = 0 to i ---
    xor    r9d, r9d
.Lj_loop:
    # r9 = j, r11 = &A[j*m], r10 = &A[i*m]

    vxorpd ymm2, ymm2, ymm2
    xor    rbx, rbx

.Lk_vec:
    cmp    rbx, r13
    jae    .Lk_done
    lea    rax, [rbx + 8]
    cmp    rax, r13
    ja     .Lk_tail
    vmovupd ymm3, [r10 + rbx*8]
    vmulpd  ymm3, [r11 + rbx*8], ymm3
    vaddpd  ymm3, ymm2, ymm2
    add    rbx, 8
    jmp    .Lk_vec
.Lk_tail:
.Lk_tail_loop:
    vmovsd xmm3, [r10 + rbx*8]
    vmulsd [r11 + rbx*8], xmm3
    vaddsd xmm3, xmm2
    inc    rbx
    cmp    rbx, r13
    jb     .Lk_tail_loop
.Lk_done:

    # Horizontal sum of ymm2
    vextractf128 $1, ymm2, xmm0
    vaddpd     xmm0, ymm2, xmm0
    vunpckhpd  xmm0, xmm0, xmm1
    vaddsd     xmm1, xmm0

    # C[i*n + j] += alpha * dot
    mov    rax, r8
    imul   rax, r12
    add    rax, r9
    shl    rax, 3
    lea    rax, [r14 + rax]

    vmulsd xmm4, xmm0
    vmovsd xmm5, [rax]
    vaddsd xmm0, xmm5
    vmovsd [rax], xmm5

    inc    r9
    lea    r11, [r11 + r13*8]
    cmp    r9, r8
    jle    .Lj_loop

    inc    r8
    cmp    r8, r12
    jb     .Louter

    vzeroupper
    movdqu (%rsp), %xmm6
    addq   $16, %rsp
    pop    r15
    pop    r14
    pop    r13
    pop    r12
    pop    rbx
    pop    rbp
    ret
