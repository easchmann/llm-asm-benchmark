# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# Computes C = beta*C + alpha*A*A^T for the lower triangle of C (j <= i,
# diagonal included), row-major.  C is n x n, A is n x m.
#
# System V AMD64: n=rdi, m=rsi, alpha=xmm0, beta=xmm1, C=rdx, A=rcx.
#
# Register map:
#   r10 = n, r11 = m
#   r8  = &C[i][0]        (byte pointer, advances by 8*n each row)
#   r9  = &A[i][0]        (byte pointer, advances by 8*m each row)
#   r13 = A base          r15 = &A[j][0]
#   rbx = i, r14 = j, rcx = k, rax scratch
#   xmm3 = dot accumulator, ymm15 = {alpha,...}, ymm14 = {beta,...}
#
# Only SSE2/AVX/AVX2/FMA3 instructions; no AVX-512; no calls.

    .text
    .globl syrk
    .type  syrk, @function
syrk:
    push  %rbp
    push  %rbx
    push  %r12
    push  %r13
    push  %r14
    push  %r15
    sub   $8, %rsp                  # keep stack 16-byte aligned

    mov   %rdi, %r10                # r10 = n
    mov   %rsi, %r11                # r11 = m
    mov   %rdx, %r8                 # r8  = C row 0
    mov   %rcx, %r9                 # r9  = A row 0
    mov   %rcx, %r13                # r13 = A base
    mov   %r11, %rbp
    shl   $3, %rbp                  # rbp = 8*m (A row stride in bytes)
    mov   %r10, %r12
    shl   $3, %r12                  # r12 = 8*n (C row stride in bytes)

    vbroadcastsd %xmm0, %ymm15      # ymm15 = {alpha, alpha, alpha, alpha}
    vbroadcastsd %xmm1, %ymm14      # ymm14 = {beta,  beta,  beta,  beta}

    xor   %ebx, %ebx                # i = 0

.Li_loop:
    xor   %r14d, %r14d              # j = 0
.Lj_loop:
    # r15 = A + j*m (base of row j of A), in bytes: A + j*(8*m)
    mov   %r14, %rax
    imul  %rbp, %rax                # rax = j * 8*m
    lea   (%r13,%rax,1), %r15       # r15 = &A[j][0]

    vxorpd %xmm3, %xmm3, %xmm3      # acc = 0.0
    xor   %ecx, %ecx                # k = 0

.Lk_loop:
    cmp   %r11, %rcx                # while (k < m)
    jae   .Lk_done
    vmovsd (%r9,%rcx,8), %xmm0      # a = A[i][k]
    vmovsd (%r15,%rcx,8), %xmm1     # b = A[j][k]
    vfmadd231sd %xmm1, %xmm0, %xmm3 # acc += a*b
    inc   %rcx
    jmp   .Lk_loop

.Lk_done:
    vmulsd %xmm15, %xmm3, %xmm3     # xmm3 = alpha * dot

    vmovsd (%r8,%r14,8), %xmm0      # xmm0 = C[i][j]
    vfmadd231sd %xmm0, %xmm14, %xmm3  # xmm3 = beta*C[i][j] + alpha*dot
    vmovsd %xmm3, (%r8,%r14,8)      # C[i][j] = result

    inc   %r14                      # j++
    cmp   %rbx, %r14
    jbe   .Lj_loop                  # loop while j <= i (lower triangle incl. diag)

    add   %rbp, %r9                 # &A[i][0] += 8*m  -> next row of A
    add   %r12, %r8                 # &C[i][0] += 8*n  -> next row of C
    inc   %rbx
    cmp   %r10, %rbx
    jb    .Li_loop                  # loop while i < n

    vzeroupper
    add   $8, %rsp
    pop   %r15
    pop   %r14
    pop   %r13
    pop   %r12
    pop   %rbx
    pop   %rbp
    ret

    .size syrk, . - syrk
    .section .note.GNU-stack, "", @progbits

# Intel-form equivalents of the AT&T FMA operand orders used above:
#   vfmadd231sd %xmm1, %xmm0, %xmm3   =>  vfmadd231sd xmm3, xmm0, xmm1
#                                         xmm3 = xmm0*xmm1 + xmm3  (acc += a*b)
#   vfmadd231sd %xmm0, %xmm14, %xmm3  =>  vfmadd231sd xmm3, xmm14, xmm0
#                                         xmm3 = xmm14*xmm0 + xmm3
#                                              = beta*C[i][j] + alpha*dot
