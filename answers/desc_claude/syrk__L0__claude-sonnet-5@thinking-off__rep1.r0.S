# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# Arguments (SysV AMD64):
#   rdi = n
#   rsi = m
#   xmm0 = alpha
#   xmm1 = beta
#   rdx = C
#   rcx = A
#
# for i in 0..n-1:
#   for j in 0..i: C[i*n+j] *= beta
#   for k in 0..m-1:
#     for j in 0..i: C[i*n+j] += alpha * A[i*m+k] * A[j*m+k]

.text
.globl syrk
.type syrk,@function

syrk:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp

    movq    %rdi, %r8          # n
    movq    %rsi, %r9          # m
    movq    %rdx, %r10         # C
    movq    %rcx, %r11         # A

    testq   %r8, %r8
    jle     .Ldone

    movsd   %xmm0, %xmm8       # alpha
    movsd   %xmm1, %xmm9       # beta

    xorq    %r12, %r12         # i = 0

.Lrow_loop:
    movq    %r12, %rax
    imulq   %r8, %rax           # i*n
    leaq    (%r10,%rax,8), %r13 # Ci = C + i*n

    leaq    1(%r12), %r14       # cnt = i+1

    # ---- Step 1: C[i, 0..i] *= beta ----
    xorq    %rbx, %rbx
.Lbeta_loop:
    cmpq    %r14, %rbx
    jge     .Lbeta_done
    movsd   (%r13,%rbx,8), %xmm2
    mulsd   %xmm9, %xmm2
    movsd   %xmm2, (%r13,%rbx,8)
    incq    %rbx
    jmp     .Lbeta_loop
.Lbeta_done:

    # Ai = A + i*m
    movq    %r12, %rax
    imulq   %r9, %rax
    leaq    (%r11,%rax,8), %rbp

    xorq    %r15, %r15          # k = 0
.Lk_loop:
    cmpq    %r9, %r15
    jge     .Lk_done

    movsd   (%rbp,%r15,8), %xmm3
    mulsd   %xmm8, %xmm3         # xmm3 = alpha * A[i,k]
    vbroadcastsd %xmm3, %ymm3

    xorq    %rbx, %rbx           # j = 0

    movq    %r14, %rax
    subq    $3, %rax             # limit for vector loop
.Lj_vec_loop:
    testq   %rax, %rax
    jle     .Lj_vec_done
    cmpq    %rax, %rbx
    jge     .Lj_vec_done

    movq    %rbx, %rcx           # j
    movq    %rcx, %rdx
    imulq   %r9, %rdx
    leaq    (%r11,%rdx,8), %rsi
    movsd   (%rsi,%r15,8), %xmm4 # A[j,k]

    addq    %r9, %rdx
    leaq    (%r11,%rdx,8), %rsi
    movsd   (%rsi,%r15,8), %xmm5 # A[j+1,k]

    addq    %r9, %rdx
    leaq    (%r11,%rdx,8), %rsi
    movsd   (%rsi,%r15,8), %xmm6 # A[j+2,k]

    addq    %r9, %rdx
    leaq    (%r11,%rdx,8), %rsi
    movsd   (%rsi,%r15,8), %xmm7 # A[j+3,k]

    unpcklpd %xmm5, %xmm4         # xmm4 = [A[j,k], A[j+1,k]]
    unpcklpd %xmm7, %xmm6         # xmm6 = [A[j+2,k], A[j+3,k]]
    vinsertf128 $1, %xmm6, %ymm4, %ymm4

    vmulpd  %ymm3, %ymm4, %ymm5

    vmovupd (%r13,%rbx,8), %ymm6
    vaddpd  %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%r13,%rbx,8)

    addq    $4, %rbx
    jmp     .Lj_vec_loop
.Lj_vec_done:

.Lj_scalar_loop:
    cmpq    %r14, %rbx
    jge     .Lj_scalar_done
    movq    %rbx, %rax
    imulq   %r9, %rax
    leaq    (%r11,%rax,8), %rsi
    movsd   (%rsi,%r15,8), %xmm4
    mulsd   %xmm3, %xmm4
    movsd   (%r13,%rbx,8), %xmm5
    addsd   %xmm4, %xmm5
    movsd   %xmm5, (%r13,%rbx,8)
    incq    %rbx
    jmp     .Lj_scalar_loop
.Lj_scalar_done:

    incq    %r15
    jmp     .Lk_loop
.Lk_done:

    incq    %r12
    cmpq    %r8, %r12
    jl      .Lrow_loop

.Ldone:
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

.size syrk, .-syrk
