# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# Args (SysV):
#   rdi = n
#   rsi = m
#   xmm0 = alpha
#   xmm1 = beta
#   rdx = C
#   rcx = A
#
# For each row i in [0, n):
#   For each col j in [0, i]:
#     dot = sum_{k=0}^{m-1} A[i*m+k] * A[j*m+k]
#     C[i*n+j] = alpha*dot + beta*C[i*n+j]

.globl syrk
.text
.p2align 4
syrk:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp

    # save args
    mov   %rdi, %r8        # n
    mov   %rsi, %r9        # m
    mov   %rdx, %r10       # C
    mov   %rcx, %r11       # A
    movsd %xmm0, alpha_save(%rip)
    movsd %xmm1, beta_save(%rip)

    test  %r8, %r8
    jle   .Ldone
    test  %r9, %r9
    jle   .Ldone

    xor   %r12, %r12       # i = 0

.Lrow_loop:
    cmp   %r12, %r8
    jle   .Ldone

    # rowA_i = A + i*m*8
    mov   %r12, %rax
    imul  %r9, %rax
    lea   (%r11,%rax,8), %r13   # r13 = A + i*m (pointer base), elements double

    xor   %r14, %r14       # j = 0

.Lcol_loop:
    cmp   %r14, %r12
    jl    .Lnext_row        # if j > i, done with this row (j ranges 0..i inclusive)

    # rowA_j = A + j*m*8
    mov   %r14, %rax
    imul  %r9, %rax
    lea   (%r11,%rax,8), %rbp   # rbp = A + j*m

    # compute dot product of rowA_i and rowA_j, length m
    xor   %rcx, %rcx            # k = 0

    vxorpd %ymm2, %ymm2, %ymm2  # accumulator vector (4 doubles)
    mov   %r9, %rax
    mov   %rax, %rbx
    and   $-4, %rbx              # rbx = m rounded down to multiple of 4

.Ldot_vec_loop:
    cmp   %rbx, %rcx
    jge   .Ldot_vec_done
    vmovupd (%r13,%rcx,8), %ymm3
    vmovupd (%rbp,%rcx,8), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    add   $4, %rcx
    jmp   .Ldot_vec_loop

.Ldot_vec_done:
    # horizontal sum of ymm2 into xmm2 scalar
    vextractf128 $1, %ymm2, %xmm5
    vaddpd %xmm5, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2   # xmm2[0] = sum

    # scalar tail
.Ldot_scalar_loop:
    cmp   %r9, %rcx
    jge   .Ldot_done
    vmovsd (%r13,%rcx,8), %xmm3
    vmovsd (%rbp,%rcx,8), %xmm4
    vmulsd %xmm4, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    inc   %rcx
    jmp   .Ldot_scalar_loop

.Ldot_done:
    # dot is in xmm2 (low double)
    # compute C[i*n+j] = alpha*dot + beta*C[i*n+j]
    mov   %r12, %rax
    imul  %r8, %rax
    add   %r14, %rax
    lea   (%r10,%rax,8), %rax    # pointer to C[i*n+j]

    movsd alpha_save(%rip), %xmm0
    mulsd %xmm2, %xmm0           # xmm0 = alpha*dot

    movsd beta_save(%rip), %xmm1
    movsd (%rax), %xmm3
    mulsd %xmm1, %xmm3           # xmm3 = beta*C[i,j]

    addsd %xmm3, %xmm0
    movsd %xmm0, (%rax)

    inc   %r14
    jmp   .Lcol_loop

.Lnext_row:
    inc   %r12
    jmp   .Lrow_loop

.Ldone:
    pop   %rbp
    pop   %r15
    pop   %r14
    pop   %r13
    pop   %r12
    pop   %rbx
    ret

.section .data
.p2align 3
alpha_save: .quad 0
beta_save:  .quad 0
