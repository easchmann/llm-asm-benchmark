# syrk: void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# System V AMD64 calling convention:
#   rdi = n
#   rsi = m
#   xmm0 = alpha
#   xmm1 = beta
#   rdx = C
#   rcx = A
#
# Computes, for i in [0,n), j in [0,i]:
#   C[i*n+j] = beta*C[i*n+j] + alpha * sum_{k=0}^{m-1} A[i*m+k]*A[j*m+k]
#
# Only the lower triangle (j <= i) of C is touched.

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

    mov     %rdi, %r8        # r8 = n
    mov     %rsi, %r9        # r9 = m
    mov     %rdx, %r10       # r10 = C
    mov     %rcx, %r11       # r11 = A
    # xmm0 = alpha, xmm1 = beta  (kept unchanged throughout)

    xor     %rax, %rax       # rax = i = 0

.Li_loop:
    cmp     %r8, %rax
    jge     .Ldone

    # rowC_i = C + i*n*8
    mov     %rax, %r13
    imul    %r8, %r13
    imul    $8, %r13
    add     %r10, %r13

    # rowA_i = A + i*m*8
    mov     %rax, %r14
    imul    %r9, %r14
    imul    $8, %r14
    add     %r11, %r14

    xor     %rbx, %rbx       # rbx = j = 0

.Lj_loop:
    cmp     %rax, %rbx
    jg      .Li_next         # if j > i, inner loop done

    # rowA_j = A + j*m*8
    mov     %rbx, %r15
    imul    %r9, %r15
    imul    $8, %r15
    add     %r11, %r15

    # dot product sum over k = 0..m-1 of A[i,k]*A[j,k]
    vxorpd  %ymm4, %ymm4, %ymm4
    xor     %rcx, %rcx       # k = 0

    mov     %r9, %rbp
    and     $-4, %rbp        # rbp = m rounded down to multiple of 4

.Lk_vec:
    cmp     %rbp, %rcx
    jge     .Lk_vec_done
    vmovupd (%r14,%rcx,8), %ymm5
    vmovupd (%r15,%rcx,8), %ymm6
    vmulpd  %ymm6, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    add     $4, %rcx
    jmp     .Lk_vec

.Lk_vec_done:
    vextractf128 $1, %ymm4, %xmm5
    vaddpd  %xmm5, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4   # xmm4[0] = sum of 4-wide partials

.Lk_scalar:
    cmp     %r9, %rcx
    jge     .Lk_done
    movsd   (%r14,%rcx,8), %xmm5
    movsd   (%r15,%rcx,8), %xmm6
    mulsd   %xmm6, %xmm5
    addsd   %xmm5, %xmm4
    inc     %rcx
    jmp     .Lk_scalar

.Lk_done:
    # xmm4 = sum
    mulsd   %xmm0, %xmm4          # alpha * sum
    movsd   (%r13,%rbx,8), %xmm5  # C[i][j]
    mulsd   %xmm1, %xmm5          # beta * C[i][j]
    addsd   %xmm5, %xmm4
    movsd   %xmm4, (%r13,%rbx,8)

    inc     %rbx
    jmp     .Lj_loop

.Li_next:
    inc     %rax
    jmp     .Li_loop

.Ldone:
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

.size syrk, .-syrk
