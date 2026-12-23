    .text
    .globl bicg
    .type bicg, @function

# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 16(%rsp) = r

bicg:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     16(%rbp), %r15          # r15 = r pointer
    test    %rdi, %rdi
    jle     .Ldone
    test    %rsi, %rsi
    jle     .Ldone

    # ---- zero s[0..m-1] ----
    xor     %rax, %rax
    vxorpd  %xmm0, %xmm0, %xmm0
    mov     %rdi, %r10
    and     $-4, %r10               # m rounded down to multiple of 4
.Lzero4:
    cmp     %r10, %rax
    jge     .Lzero1_chk
    vmovupd %ymm0, (%rcx,%rax,8)
    add     $4, %rax
    jmp     .Lzero4
.Lzero1_chk:
    cmp     %rdi, %rax
    jge     .Lzero_done
.Lzero1:
    vmovsd  %xmm0, (%rcx,%rax,8)
    add     $1, %rax
    cmp     %rdi, %rax
    jl      .Lzero1
.Lzero_done:

    # r11 = m & -4  (vector trip count in elements)
    mov     %rdi, %r11
    and     $-4, %r11

    xor     %r12, %r12              # i = 0
    mov     %rdx, %r13              # row pointer = A

.Lrow_loop:
    # broadcast r[i]
    vbroadcastsd (%r15,%r12,8), %ymm3

    vxorpd  %ymm4, %ymm4, %ymm4     # q accumulator (4 lanes)
    xor     %rax, %rax              # j = 0

    cmp     %r11, %rax
    jge     .Ltail_setup

.Lvec_loop:
    vmovupd (%r13,%rax,8), %ymm0            # A[i][j..j+3]
    vmovupd (%rcx,%rax,8), %ymm1            # s[j..j+3]
    vmovupd (%r9,%rax,8), %ymm2             # p[j..j+3]
    vfmadd231pd %ymm0, %ymm3, %ymm1         # s += A * r[i]
    vmovupd %ymm1, (%rcx,%rax,8)
    vfmadd231pd %ymm0, %ymm2, %ymm4         # qacc += A * p
    add     $4, %rax
    cmp     %r11, %rax
    jl      .Lvec_loop

.Ltail_setup:
    # horizontal sum of ymm4 -> xmm5
    vextractf128 $1, %ymm4, %xmm5
    vaddpd  %xmm5, %xmm4, %xmm5
    vunpckhpd %xmm5, %xmm5, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5

    cmp     %rdi, %rax
    jge     .Lrow_store

.Lscal_loop:
    vmovsd  (%r13,%rax,8), %xmm0            # A[i][j]
    vmovsd  (%rcx,%rax,8), %xmm1            # s[j]
    vfmadd231sd %xmm3, %xmm0, %xmm1         # s[j] += A*r[i]
    vmovsd  %xmm1, (%rcx,%rax,8)
    vmovsd  (%r9,%rax,8), %xmm2             # p[j]
    vfmadd231sd %xmm2, %xmm0, %xmm5         # qacc += A*p[j]
    add     $1, %rax
    cmp     %rdi, %rax
    jl      .Lscal_loop

.Lrow_store:
    vmovsd  %xmm5, (%r8,%r12,8)             # q[i] = qacc

    lea     (%r13,%rdi,8), %r13             # row += m
    add     $1, %r12
    cmp     %rsi, %r12
    jl      .Lrow_loop

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
