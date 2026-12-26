# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# Computes:
#   s[j] = sum_i A[i*m + j] * r[i]      (s = A^T * r,  length m)
#   q[i] = sum_j A[i*m + j] * p[j]      (q = A   * p,  length n)
#
# Rows are processed one at a time: for each row i the row is loaded
# 4 doubles at a time (two SSE2 pairs), multiplied by p[j..j+3] and
# accumulated into q[i], while the same products scaled by r[i] are
# added into s[j..j+3].  Remaining 0-3 elements are handled scalar.
# Only SSE2 is used, so this runs on any x86-64 CPU.

    .text
    .globl  bicg
    .type   bicg, @function
bicg:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp                 # keep stack 16-byte aligned

    # Register assignment:
    #   r11 = m                 rbx = row counter (n .. 1)
    #   rbp = current row of A  r12 = s (base, indexed by j)
    #   r13 = p (base)          r14 = r (advances per row)
    #   r15 = q (advances per row)   r10 = j, rax = scratch
    mov     %rdi, %r11
    mov     %rsi, %rbx
    mov     %rdx, %rbp
    mov     %rcx, %r12
    mov     %r8,  %r15
    mov     %r9,  %r13
    mov     64(%rsp), %r14           # 7th argument: r

.Lrow:
    # broadcast r[i] into both lanes of xmm0
    movsd   (%r14), %xmm0
    unpcklpd %xmm0, %xmm0

    # zero the two q accumulators (each covers 2 of the 4 lanes)
    xorpd   %xmm5, %xmm5
    xorpd   %xmm4, %xmm4

    # number of doubles processed by the vector loop: m & ~3
    mov     %r11, %rax
    and     $-4, %rax
    xor     %r10, %r10               # j = 0

.Lvec:
    cmp     %rax, %r10
    jae     .Ltail

    # prod0 = A[i][j..j+1] * p[j..j+1]
    movupd  (%rbp,%r10,8), %xmm1
    movupd  16(%rbp,%r10,8), %xmm2
    movupd  (%r13,%r10,8), %xmm8
    movupd  16(%r13,%r10,8), %xmm9
    mulpd   %xmm8, %xmm1
    mulpd   %xmm9, %xmm2

    # accumulate into q[i]
    addpd   %xmm1, %xmm5
    addpd   %xmm2, %xmm4

    # s[j..j+3] += prod * r[i]
    movapd  %xmm1, %xmm10
    movapd  %xmm2, %xmm11
    mulpd   %xmm0, %xmm10
    mulpd   %xmm0, %xmm11
    movupd  (%r12,%r10,8), %xmm3
    addpd   %xmm10, %xmm3
    movupd  %xmm3, (%r12,%r10,8)
    movupd  16(%r12,%r10,8), %xmm3
    addpd   %xmm11, %xmm3
    movupd  %xmm3, 16(%r12,%r10,8)

    add     $4, %r10
    jmp     .Lvec

.Ltail:
    # scalar remainder (up to 3 elements)
    cmp     %r11, %r10
    jae     .Lstoreq

    movsd   (%rbp,%r10,8), %xmm1     # a = A[i][j]  (upper lane zeroed)
    movapd  %xmm1, %xmm3
    mulpd   %xmm0, %xmm3             # a * r[i]
    addsd   (%r12,%r10,8), %xmm3     # += s[j]
    movsd   %xmm3, (%r12,%r10,8)     # s[j] = result

    movsd   (%r13,%r10,8), %xmm2     # p[j]
    mulsd   %xmm2, %xmm1             # a * p[j]
    addsd   %xmm1, %xmm5             # accumulate into q[i]

    inc     %r10
    jmp     .Ltail

.Lstoreq:
    # horizontal sum: xmm5 = [q0+q2, q1+q3]
    addpd   %xmm4, %xmm5
    movapd  %xmm5, %xmm1
    unpckhpd %xmm1, %xmm1             # [q1+q3, q1+q3]
    addsd   %xmm1, %xmm5              # total
    movsd   %xmm5, (%r15)             # q[i] = result
    add     $8, %r15

    # advance to next row of A and next element of r
    lea     (%rbp,%r11,8), %rbp       # + m*8 bytes
    add     $8, %r14
    dec     %rbx
    jne     .Lrow

    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size   bicg, .-bicg
