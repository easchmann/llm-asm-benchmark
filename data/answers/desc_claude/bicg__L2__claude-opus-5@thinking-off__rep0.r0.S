    .text
    .globl bicg
    .type bicg, @function

# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, [rsp+8] = r

bicg:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     16(%rbp), %r10          # r pointer  (return addr at 8(%rbp))

    mov     %rdi, %r11              # m
    mov     %rsi, %rbx              # n
    mov     %rdx, %r12              # A
    mov     %rcx, %r13              # s
    mov     %r8,  %r14              # q
    mov     %r9,  %r15              # p

    # ---- zero s[0..m-1] ----
    vxorpd  %xmm0, %xmm0, %xmm0
    xor     %rax, %rax
    mov     %r11, %rcx
    and     $-4, %rcx               # multiple-of-4 count
    je      .Lzs_tail
.Lzs_loop4:
    vmovupd %ymm0, (%r13,%rax,8)
    add     $4, %rax
    cmp     %rcx, %rax
    jb      .Lzs_loop4
.Lzs_tail:
    cmp     %r11, %rax
    jae     .Lzs_done
.Lzs_loop1:
    vmovsd  %xmm0, (%r13,%rax,8)
    inc     %rax
    cmp     %r11, %rax
    jb      .Lzs_loop1
.Lzs_done:

    # ---- main loop over rows ----
    xor     %r8, %r8                # i = 0
    mov     %r11, %rcx
    shl     $3, %rcx                # row stride in bytes = m*8

.Lrow:
    # rsi = &A[i*m]
    mov     %r12, %rsi

    vbroadcastsd (%r10,%r8,8), %ymm3     # ri = r[i] broadcast
    vxorpd  %ymm0, %ymm0, %ymm0          # q accumulator (4 lanes)
    vxorpd  %xmm1, %xmm1, %xmm1          # scalar q accumulator

    xor     %rax, %rax                   # j = 0
    mov     %r11, %rdx
    and     $-4, %rdx
    je      .Lcol_tail

.Lcol4:
    vmovupd (%rsi,%rax,8), %ymm4         # A[i][j..j+3]
    vmovupd (%r15,%rax,8), %ymm5         # p[j..j+3]
    vfmadd231pd %ymm4, %ymm5, %ymm0      # q acc += A*p
    vmovupd (%r13,%rax,8), %ymm6         # s[j..j+3]
    vfmadd231pd %ymm4, %ymm3, %ymm6      # s += ri*A
    vmovupd %ymm6, (%r13,%rax,8)
    add     $4, %rax
    cmp     %rdx, %rax
    jb      .Lcol4

.Lcol_tail:
    cmp     %r11, %rax
    jae     .Lcol_done
.Lcol1:
    vmovsd  (%rsi,%rax,8), %xmm4
    vmovsd  (%r15,%rax,8), %xmm5
    vfmadd231sd %xmm4, %xmm5, %xmm1
    vmovsd  (%r13,%rax,8), %xmm6
    vfmadd231sd %xmm4, %xmm3, %xmm6
    vmovsd  %xmm6, (%r13,%rax,8)
    inc     %rax
    cmp     %r11, %rax
    jb      .Lcol1
.Lcol_done:

    # horizontal sum of ymm0 + xmm1 -> q[i]
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r14,%r8,8)

    add     %rcx, %r12                   # A += m
    inc     %r8
    cmp     %rbx, %r8
    jb      .Lrow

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
