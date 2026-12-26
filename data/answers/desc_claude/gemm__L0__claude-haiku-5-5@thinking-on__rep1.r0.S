# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# System V AMD64 arguments:
#   rdi = ni, rsi = nj, rdx = nk, xmm0 = alpha, xmm1 = beta,
#   rcx = C, r8 = A, r9 = B
#
# Register use:
#   rbx = ni (rows remaining)      r12 = nj
#   r13 = nk                       r14 = C row pointer
#   r15 = A row pointer            r9  = B base (unchanged)
#   r10 = B row k pointer          r11 = k
#   rbp = j                        xmm12 = alpha
#   ymm13 = beta broadcast
#
# Floating-point order matches the reference: t = alpha*A[i,k],
# then C[i,j] += t*B[k,j]. No FMA is used, so results are bit-identical
# to the scalar C code.

    .text
    .globl gemm
    .type  gemm, @function

gemm:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov  %rdi, %rbx            # ni
    mov  %rsi, %r12            # nj
    mov  %rdx, %r13            # nk
    mov  %rcx, %r14            # C row pointer
    mov  %r8,  %r15            # A row pointer
                               # r9 = B base

    vmovapd    %xmm0, %xmm12           # alpha
    vbroadcastsd %xmm1, %ymm13         # beta (broadcast); low lane = beta

    test %rbx, %rbx
    jz   .Lend

.Lrow:
    # ---- C_row *= beta ----
    xor  %ebp, %ebp            # j = 0
.Lbv:
    lea  4(%rbp), %rax
    cmp  %r12, %rax
    ja   .Lbs                  # j+4 > nj -> scalar tail
    vmulpd   (%r14,%rbp,8), %ymm13, %ymm0
    vmovupd  %ymm0, (%r14,%rbp,8)
    add  $4, %rbp
    jmp  .Lbv

.Lbs:
    cmp  %r12, %rbp
    jae  .Lk_init
    vmovsd   (%r14,%rbp,8), %xmm0
    vmulsd   %xmm13, %xmm0, %xmm0
    vmovsd   %xmm0, (%r14,%rbp,8)
    inc  %rbp
    jmp  .Lbs

    # ---- C_row += alpha * A[i,k] * B[k,:] for all k ----
.Lk_init:
    xor  %r11d, %r11d          # k = 0
    mov  %r9, %r10             # B row k = B base
.Lk:
    cmp  %r13, %r11
    jae  .Lrow_next

    vmovsd   (%r15,%r11,8), %xmm2      # A[i,k]
    vmulsd   %xmm12, %xmm2, %xmm2      # t = A[i,k] * alpha
    vbroadcastsd %xmm2, %ymm2          # broadcast t

    xor  %ebp, %ebp            # j = 0
.Ljv:
    lea  4(%rbp), %rax
    cmp  %r12, %rax
    ja   .Ljs
    vmovupd  (%r10,%rbp,8), %ymm3      # B[k, j..j+3]
    vmulpd   %ymm2, %ymm3, %ymm3       # t * B
    vmovupd  (%r14,%rbp,8), %ymm4      # C[i, j..j+3]
    vaddpd   %ymm3, %ymm4, %ymm4
    vmovupd  %ymm4, (%r14,%rbp,8)
    add  $4, %rbp
    jmp  .Ljv

.Ljs:
    cmp  %r12, %rbp
    jae  .Lk_next
    vmovsd   (%r10,%rbp,8), %xmm3
    vmulsd   %xmm2, %xmm3, %xmm3
    vaddsd   (%r14,%rbp,8), %xmm3, %xmm3
    vmovsd   %xmm3, (%r14,%rbp,8)
    inc  %rbp
    jmp  .Ljs

.Lk_next:
    inc  %r11
    lea  (%r10,%r12,8), %r10          # next B row
    jmp  .Lk

.Lrow_next:
    lea  (%r14,%r12,8), %r14          # C += nj
    lea  (%r15,%r13,8), %r15          # A += nk
    dec  %rbx
    jnz  .Lrow

.Lend:
    vzeroupper
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret

    .size gemm, .-gemm

    .section .note.GNU-stack,"",@progbits
