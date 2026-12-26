    .text
    .globl syrk
    .type   syrk, @function

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
#
# C[i][j] = beta*C[i][j] + alpha * sum_k A[i][k]*A[j][k]   for j <= i
#
# Stack frame (relative to rbp):
#   -8   : n
#   -16  : m
#   -24  : C base
#   -32  : A base
#   -40  : n*8  (C row stride)
#   -48  : m*8  (A row stride)
#   -56  : i
#   -64  : &A[i][0]
#   -72  : &C[i][0]

syrk:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $104, %rsp

    test    %rdi, %rdi
    jle     .Ldone
    test    %rsi, %rsi
    jle     .Ldone

    vbroadcastsd %xmm0, %ymm14          # alpha x4
    vbroadcastsd %xmm1, %ymm15          # beta  x4

    mov     %rdi, -8(%rbp)              # n
    mov     %rsi, -16(%rbp)             # m
    mov     %rdx, -24(%rbp)             # C
    mov     %rcx, -32(%rbp)             # A
    lea     0(,%rdi,8), %rax
    mov     %rax, -40(%rbp)             # n*8
    lea     0(,%rsi,8), %rax
    mov     %rax, -48(%rbp)             # m*8

    xor     %rax, %rax
    mov     %rax, -56(%rbp)             # i = 0
    mov     %rcx, -64(%rbp)             # &A[i][0]
    mov     %rdx, -72(%rbp)             # &C[i][0]

# ============================ row loop =============================
.Lrow_loop:
    mov     -64(%rbp), %r14             # r14 = Ai  = &A[i][0]
    mov     -72(%rbp), %r15             # r15 = Ci  = &C[i][0]
    mov     -48(%rbp), %r13             # r13 = m*8 (A row stride)
    mov     -16(%rbp), %r12             # r12 = m
    mov     -32(%rbp), %r11             # r11 = Aj = &A[0][0]  (j = 0)

    mov     -56(%rbp), %rbx
    lea     1(%rbx), %rbx               # rbx = number of columns to do = i+1
    xor     %r10, %r10                  # r10 = j = 0

# ------------------- 4 columns of C at a time ----------------------
.Lcol4:
    cmp     $4, %rbx
    jl      .Lcol1

    vxorpd  %ymm4, %ymm4, %ymm4         # acc for j+0
    vxorpd  %ymm5, %ymm5, %ymm5         # acc for j+1
    vxorpd  %ymm6, %ymm6, %ymm6         # acc for j+2
    vxorpd  %ymm7, %ymm7, %ymm7         # acc for j+3

    mov     %r11, %rax                  # rax = &A[j+0][0]
    lea     (%rax,%r13), %rcx           # rcx = &A[j+1][0]
    lea     (%rcx,%r13), %rdx           # rdx = &A[j+2][0]
    lea     (%rdx,%r13), %rsi           # rsi = &A[j+3][0]

    xor     %r8, %r8                    # k = 0
    mov     %r12, %r9
    and     $-4, %r9                    # r9 = m - (m & 3)

.Lk4_4:
    cmp     %r9, %r8
    jge     .Lk1_4
    vmovupd (%r14,%r8,8), %ymm0         # A[i][k..k+3]
    vmovupd (%rax,%r8,8), %ymm1
    vmovupd (%rcx,%r8,8), %ymm2
    vmovupd (%rdx,%r8,8), %ymm3
    vfmadd231pd %ymm0, %ymm1, %ymm4
    vfmadd231pd %ymm0, %ymm2, %ymm5
    vfmadd231pd %ymm0, %ymm3, %ymm6
    vmovupd (%rsi,%r8,8), %ymm1
    vfmadd231pd %ymm0, %ymm1, %ymm7
    add     $4, %r8
    jmp     .Lk4_4

.Lk1_4:                                 # scalar tail over k
    cmp     %r12, %r8
    jge     .Lred_4
    vmovsd  (%r14,%r8,8), %xmm0
    vmovsd  (%rax,%r8,8), %xmm1
    vmovsd  (%rcx,%r8,8), %xmm2
    vmovsd  (%rdx,%r8,8), %xmm3
    vfmadd231sd %xmm0, %xmm1, %xmm4
    vfmadd231sd %xmm0, %xmm2, %xmm5
    vfmadd231sd %xmm0, %xmm3, %xmm6
    vmovsd  (%rsi,%r8,8), %xmm1
    vfmadd231sd %xmm0, %xmm1, %xmm7
    add     $1, %r8
    jmp     .Lk1_4

.Lred_4:
    # horizontal sum of ymm4..ymm7 -> one ymm with the 4 dot products
    vhaddpd %ymm5, %ymm4, %ymm0         # [a0+a1, b0+b1, a2+a3, b2+b3]
    vhaddpd %ymm7, %ymm6, %ymm1         # [c0+c1, d0+d1, c2+c3, d2+d3]
    vperm2f128 $0x20, %ymm1, %ymm0, %ymm2   # low halves:  [a01,b01,c01,d01]
    vperm2f128 $0x31, %ymm1, %ymm0, %ymm3   # high halves: [a23,b23,c23,d23]
    vaddpd  %ymm3, %ymm2, %ymm0         # ymm0 = 4 dot products

    # C[i][j..j+3] = beta*C + alpha*dot
    vmovupd (%r15,%r10,8), %ymm1
    vmulpd  %ymm15, %ymm1, %ymm1
    vfmadd231pd %ymm14, %ymm0, %ymm1
    vmovupd %ymm1, (%r15,%r10,8)

    add     $4, %r10                    # j += 4
    sub     $4, %rbx
    lea     (%r13,%r13), %rax
    add     %rax, %r11
    add     %rax, %r11                  # Aj += 4 rows
    jmp     .Lcol4

# ------------------- remaining columns, one at a time --------------
.Lcol1:
    test    %rbx, %rbx
    jle     .Lrow_next

    vxorpd  %ymm4, %ymm4, %ymm4
    mov     %r11, %rax                  # &A[j][0]
    xor     %r8, %r8                    # k = 0
    mov     %r12, %r9
    and     $-4, %r9

.Lk4_1:
    cmp     %r9, %r8
    jge     .Lk1_1
    vmovupd (%r14,%r8,8), %ymm0
    vmovupd (%rax,%r8,8), %ymm1
    vfmadd231pd %ymm0, %ymm1, %ymm4
    add     $4, %r8
    jmp     .Lk4_1

.Lk1_1:
    cmp     %r12, %r8
    jge     .Lred_1
    vmovsd  (%r14,%r8,8), %xmm0
    vmovsd  (%rax,%r8,8), %xmm1
    vfmadd231sd %xmm0, %xmm1, %xmm4
    add     $1, %r8
    jmp     .Lk1_1

.Lred_1:
    vextractf128 $1, %ymm4, %xmm1
    vaddpd  %xmm1, %xmm4, %xmm1         # [s0+s2, s1+s3]
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm0         # scalar dot product

    vmovsd  (%r15,%r10,8), %xmm1
    vmulsd  %xmm15, %xmm1, %xmm1        # beta * C[i][j]
    vfmadd231sd %xmm14, %xmm0, %xmm1    # + alpha * dot
    vmovsd  %xmm1, (%r15,%r10,8)

    add     $1, %r10
    sub     $1, %rbx
    add     %r13, %r11                  # Aj += 1 row
    jmp     .Lcol1

# ---------------------------- next row -----------------------------
.Lrow_next:
    mov     -56(%rbp), %rax
    add     $1, %rax
    mov     %rax, -56(%rbp)             # i++
    cmp     -8(%rbp), %rax
    jge     .Ldone

    mov     -64(%rbp), %rax
    add     -48(%rbp), %rax
    mov     %rax, -64(%rbp)             # Ai += m*8
    mov     -72(%rbp), %rax
    add     -40(%rbp), %rax
    mov     %rax, -72(%rbp)             # Ci += n*8
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    add     $104, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
