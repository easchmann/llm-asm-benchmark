    .text
    .globl trmm
    .type trmm, @function

# void trmm(long m, long n, double alpha, const double *A, double *B)
#   rdi = m
#   rsi = n
#   xmm0 = alpha
#   rdx = A
#   rcx = B

trmm:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    test    %rdi, %rdi
    jle     .Ldone
    test    %rsi, %rsi
    jle     .Ldone

    # broadcast alpha into ymm15
    vbroadcastsd %xmm0, %ymm15

    # m = rdi, n = rsi, A = rdx, B = rcx
    mov     %rsi, %r8
    shl     $3, %r8              # r8 = n*8 = row stride of B in bytes

    mov     %rdi, %r9
    shl     $3, %r9              # r9 = m*8 = row stride of A in bytes

    xor     %r10, %r10           # i = 0
    mov     %rcx, %r11           # r11 = &B[i*n]  (pointer to row i of B)

#-----------------------------------------------------------------------
# outer loop over i
#-----------------------------------------------------------------------
.Li_loop:
    # k runs from i+1 to m-1
    lea     1(%r10), %r12        # k = i+1

    # pointer to A[k*m + i]:  A + k*m*8 + i*8
    mov     %r12, %rax
    imul    %r9, %rax            # k*m*8
    lea     (%rdx,%rax), %r13
    lea     (%r13,%r10,8), %r13  # r13 = &A[k*m+i]

    # pointer to B row k
    mov     %r11, %r14
    add     %r8, %r14            # r14 = &B[(i+1)*n]

    cmp     %rdi, %r12
    jge     .Lscale              # no k iterations

.Lk_loop:
    # broadcast A[k*m+i]
    vbroadcastsd (%r13), %ymm14

    xor     %rbx, %rbx           # j = 0

    # how many j's: n (rsi)
    mov     %rsi, %r15
    and     $-16, %r15           # vectorized-by-16 count
    jz      .Lj8_pre

.Lj16_loop:
    vmovupd (%r11,%rbx,8),    %ymm0
    vmovupd 32(%r11,%rbx,8),  %ymm1
    vmovupd 64(%r11,%rbx,8),  %ymm2
    vmovupd 96(%r11,%rbx,8),  %ymm3
    vmovupd (%r14,%rbx,8),    %ymm4
    vmovupd 32(%r14,%rbx,8),  %ymm5
    vmovupd 64(%r14,%rbx,8),  %ymm6
    vmovupd 96(%r14,%rbx,8),  %ymm7
    vfmadd231pd %ymm14, %ymm4, %ymm0
    vfmadd231pd %ymm14, %ymm5, %ymm1
    vfmadd231pd %ymm14, %ymm6, %ymm2
    vfmadd231pd %ymm14, %ymm7, %ymm3
    vmovupd %ymm0, (%r11,%rbx,8)
    vmovupd %ymm1, 32(%r11,%rbx,8)
    vmovupd %ymm2, 64(%r11,%rbx,8)
    vmovupd %ymm3, 96(%r11,%rbx,8)
    add     $16, %rbx
    cmp     %r15, %rbx
    jb      .Lj16_loop

.Lj8_pre:
    mov     %rsi, %r15
    and     $-8, %r15
    cmp     %r15, %rbx
    jae     .Lj4_pre

.Lj8_loop:
    vmovupd (%r11,%rbx,8),    %ymm0
    vmovupd 32(%r11,%rbx,8),  %ymm1
    vmovupd (%r14,%rbx,8),    %ymm4
    vmovupd 32(%r14,%rbx,8),  %ymm5
    vfmadd231pd %ymm14, %ymm4, %ymm0
    vfmadd231pd %ymm14, %ymm5, %ymm1
    vmovupd %ymm0, (%r11,%rbx,8)
    vmovupd %ymm1, 32(%r11,%rbx,8)
    add     $8, %rbx
    cmp     %r15, %rbx
    jb      .Lj8_loop

.Lj4_pre:
    mov     %rsi, %r15
    and     $-4, %r15
    cmp     %r15, %rbx
    jae     .Lj1_pre

.Lj4_loop:
    vmovupd (%r11,%rbx,8),    %ymm0
    vmovupd (%r14,%rbx,8),    %ymm4
    vfmadd231pd %ymm14, %ymm4, %ymm0
    vmovupd %ymm0, (%r11,%rbx,8)
    add     $4, %rbx
    cmp     %r15, %rbx
    jb      .Lj4_loop

.Lj1_pre:
    cmp     %rsi, %rbx
    jae     .Lk_next

.Lj1_loop:
    vmovsd  (%r11,%rbx,8), %xmm0
    vmovsd  (%r14,%rbx,8), %xmm4
    vfmadd231sd %xmm14, %xmm4, %xmm0
    vmovsd  %xmm0, (%r11,%rbx,8)
    add     $1, %rbx
    cmp     %rsi, %rbx
    jb      .Lj1_loop

.Lk_next:
    add     %r9, %r13            # advance A pointer one row (m*8)
    add     %r8, %r14            # advance B pointer one row (n*8)
    inc     %r12
    cmp     %rdi, %r12
    jl      .Lk_loop

#-----------------------------------------------------------------------
# scale row i by alpha
#-----------------------------------------------------------------------
.Lscale:
    xor     %rbx, %rbx
    mov     %rsi, %r15
    and     $-16, %r15
    jz      .Ls8_pre

.Ls16_loop:
    vmulpd  (%r11,%rbx,8),   %ymm15, %ymm0
    vmulpd  32(%r11,%rbx,8), %ymm15, %ymm1
    vmulpd  64(%r11,%rbx,8), %ymm15, %ymm2
    vmulpd  96(%r11,%rbx,8), %ymm15, %ymm3
    vmovupd %ymm0, (%r11,%rbx,8)
    vmovupd %ymm1, 32(%r11,%rbx,8)
    vmovupd %ymm2, 64(%r11,%rbx,8)
    vmovupd %ymm3, 96(%r11,%rbx,8)
    add     $16, %rbx
    cmp     %r15, %rbx
    jb      .Ls16_loop

.Ls8_pre:
    mov     %rsi, %r15
    and     $-8, %r15
    cmp     %r15, %rbx
    jae     .Ls4_pre

.Ls8_loop:
    vmulpd  (%r11,%rbx,8),   %ymm15, %ymm0
    vmulpd  32(%r11,%rbx,8), %ymm15, %ymm1
    vmovupd %ymm0, (%r11,%rbx,8)
    vmovupd %ymm1, 32(%r11,%rbx,8)
    add     $8, %rbx
    cmp     %r15, %rbx
    jb      .Ls8_loop

.Ls4_pre:
    mov     %rsi, %r15
    and     $-4, %r15
    cmp     %r15, %rbx
    jae     .Ls1_pre

.Ls4_loop:
    vmulpd  (%r11,%rbx,8), %ymm15, %ymm0
    vmovupd %ymm0, (%r11,%rbx,8)
    add     $4, %rbx
    cmp     %r15, %rbx
    jb      .Ls4_loop

.Ls1_pre:
    cmp     %rsi, %rbx
    jae     .Li_next

.Ls1_loop:
    vmulsd  (%r11,%rbx,8), %xmm15, %xmm0
    vmovsd  %xmm0, (%r11,%rbx,8)
    add     $1, %rbx
    cmp     %rsi, %rbx
    jb      .Ls1_loop

.Li_next:
    add     %r8, %r11            # next row of B
    inc     %r10
    cmp     %rdi, %r10
    jl      .Li_loop

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
