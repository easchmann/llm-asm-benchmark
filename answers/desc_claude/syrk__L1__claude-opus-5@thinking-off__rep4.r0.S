    .text
    .globl  syrk
    .type   syrk, @function

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#   rdi = n
#   rsi = m
#   xmm0 = alpha
#   xmm1 = beta
#   rdx = C
#   rcx = A

syrk:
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

    # Broadcast alpha and beta into ymm14 / ymm15
    vbroadcastsd %xmm0, %ymm14          # alpha
    vbroadcastsd %xmm1, %ymm15          # beta

    # r8  = i (row index)
    # r9  = A + i*m*8   (pointer to row i of A)
    # r10 = C + i*n*8   (pointer to row i of C)
    xor     %r8, %r8
    mov     %rcx, %r9
    mov     %rdx, %r10

    # r11 = m*8 (row stride of A in bytes)
    mov     %rsi, %r11
    shl     $3, %r11
    # rbx = n*8 (row stride of C in bytes)
    mov     %rdi, %rbx
    shl     $3, %rbx

    # r13 = m & ~3  (number of k handled by vector loop)
    mov     %rsi, %r13
    and     $-4, %r13

.Lrow_loop:
    # ---- inner loop over j = 0 .. i ----
    # r12 = j
    # r14 = A + j*m*8 (pointer to row j of A)
    xor     %r12, %r12
    mov     %rcx, %r14

    # number of j iterations = i+1; do pairs while j+1 <= i
    mov     %r8, %r15                   # r15 = i
.Lcol_loop2:
    cmp     %r15, %r12
    jge     .Lcol_tail                  # j >= i -> only single left
    lea     1(%r12), %rax
    cmp     %r15, %rax
    jg      .Lcol_tail                  # j+1 > i -> only single left

    # ---- compute two dot products: row i . row j   and   row i . row (j+1) ----
    vxorpd  %ymm2, %ymm2, %ymm2         # acc0
    vxorpd  %ymm3, %ymm3, %ymm3         # acc1
    xor     %rax, %rax                  # k = 0
    test    %r13, %r13
    jz      .Lk2_tail

    lea     (%r14, %r11), %r15          # A + (j+1)*m*8
.Lk2_loop:
    vmovupd (%r9, %rax, 8), %ymm4       # A[i][k..k+3]
    vmovupd (%r14, %rax, 8), %ymm5
    vmovupd (%r15, %rax, 8), %ymm6
    vfmadd231pd %ymm4, %ymm5, %ymm2
    vfmadd231pd %ymm4, %ymm6, %ymm3
    add     $4, %rax
    cmp     %r13, %rax
    jb      .Lk2_loop

    mov     %r8, %r15                   # restore i

.Lk2_tail:
    cmp     %rsi, %rax
    jae     .Lk2_reduce
    lea     (%r14, %r11), %r15          # A + (j+1)*m*8
.Lk2_tail_loop:
    vmovsd  (%r9, %rax, 8), %xmm4
    vmovsd  (%r14, %rax, 8), %xmm5
    vmovsd  (%r15, %rax, 8), %xmm6
    vfmadd231sd %xmm4, %xmm5, %xmm2
    vfmadd231sd %xmm4, %xmm6, %xmm3
    inc     %rax
    cmp     %rsi, %rax
    jb      .Lk2_tail_loop
    mov     %r8, %r15                   # restore i

.Lk2_reduce:
    # horizontal sum of ymm2 -> xmm2, ymm3 -> xmm3
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

    vextractf128 $1, %ymm3, %xmm5
    vaddpd  %xmm5, %xmm3, %xmm3
    vunpckhpd %xmm3, %xmm3, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3

    # C[i][j]   = beta*C[i][j]   + alpha*acc0
    vmovsd  (%r10, %r12, 8), %xmm6
    vmulsd  %xmm15, %xmm6, %xmm6
    vfmadd231sd %xmm14, %xmm2, %xmm6
    vmovsd  %xmm6, (%r10, %r12, 8)

    # C[i][j+1] = beta*C[i][j+1] + alpha*acc1
    vmovsd  8(%r10, %r12, 8), %xmm7
    vmulsd  %xmm15, %xmm7, %xmm7
    vfmadd231sd %xmm14, %xmm3, %xmm7
    vmovsd  %xmm7, 8(%r10, %r12, 8)

    add     $2, %r12
    lea     (%r14, %r11, 2), %r14
    jmp     .Lcol_loop2

.Lcol_tail:
    # handle a possible single remaining j (j <= i)
    cmp     %r8, %r12
    ja      .Lnext_row

    vxorpd  %ymm2, %ymm2, %ymm2
    xor     %rax, %rax
    test    %r13, %r13
    jz      .Lk1_tail
.Lk1_loop:
    vmovupd (%r9, %rax, 8), %ymm4
    vmovupd (%r14, %rax, 8), %ymm5
    vfmadd231pd %ymm4, %ymm5, %ymm2
    add     $4, %rax
    cmp     %r13, %rax
    jb      .Lk1_loop

.Lk1_tail:
    cmp     %rsi, %rax
    jae     .Lk1_reduce
.Lk1_tail_loop:
    vmovsd  (%r9, %rax, 8), %xmm4
    vmovsd  (%r14, %rax, 8), %xmm5
    vfmadd231sd %xmm4, %xmm5, %xmm2
    inc     %rax
    cmp     %rsi, %rax
    jb      .Lk1_tail_loop

.Lk1_reduce:
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

    vmovsd  (%r10, %r12, 8), %xmm6
    vmulsd  %xmm15, %xmm6, %xmm6
    vfmadd231sd %xmm14, %xmm2, %xmm6
    vmovsd  %xmm6, (%r10, %r12, 8)

.Lnext_row:
    inc     %r8
    add     %r11, %r9                   # A += m*8
    add     %rbx, %r10                  # C += n*8
    cmp     %rdi, %r8
    jb      .Lrow_loop

    vzeroupper
.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
