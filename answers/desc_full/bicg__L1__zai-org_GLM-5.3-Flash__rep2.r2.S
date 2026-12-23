# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# A is n x m, row-major: A[i*m + j]
# s[j] = sum_i r[i] * A[i][j]   (s zeroed first)
# q[i] = sum_j A[i][j] * p[j]
#
# System V AMD64 args:
#   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 8(%rsp) = r

    .text
    .globl bicg
    .type  bicg, @function
    .p2align 4
bicg:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    # with 6 pushes, first stack argument (r) is at 56(%rsp)
    mov  %rdi, %rbx              # rbx = m
    mov  %rsi, %r11              # r11 = n (row counter)
    mov  %rdx, %r12              # r12 = current row pointer of A
    mov  %rcx, %r13              # r13 = s pointer (fixed)
    mov  %r8,  %r14              # r14 = q pointer
    mov  %r9,  %r15              # r15 = p pointer (fixed)
    mov  56(%rsp), %rbp          # rbp = r pointer

    #---------- zero s ----------
    vxorpd %ymm0, %ymm0, %ymm0
    xor  %eax, %eax              # j = 0
.Lzero_vec:
    mov  %rbx, %r10
    sub  %rax, %r10
    cmp  $4, %r10
    jl   .Lzero_tail
    vmovupd %ymm0, (%r13,%rax,8)
    add  $4, %rax
    jmp  .Lzero_vec
.Lzero_tail:
    cmp  %rbx, %rax
    jae  .Lzero_done
    vmovsd %xmm0, (%r13,%rax,8)
    inc  %rax
    jmp  .Lzero_tail
.Lzero_done:

    #---------- main loop over rows ----------
.Lrow_loop:
    # q[i] = A[i,:] . p
    vxorpd %ymm0, %ymm0, %ymm0
    xor  %eax, %eax              # j = 0
.Ldot_vec:
    mov  %rbx, %r10
    sub  %rax, %r10
    cmp  $4, %r10
    jl   .Ldot_reduce
    vmovupd (%r12,%rax,8), %ymm1     # A[i][j..j+3]
    vmovupd (%r15,%rax,8), %ymm2     # p[j..j+3]
    vmulpd %ymm2, %ymm1, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0
    add  $4, %rax
    jmp  .Ldot_vec
.Ldot_reduce:
    # ymm0 = [x0, x1, x2, x3] -> collapse to lane 0 = x0+x1+x2+x3
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0       # [x0+x2, x1+x3]
    vhaddpd %xmm0, %xmm0, %xmm0      # both lanes = full sum (single add suffices)
.Ldot_tail:
    cmp  %rbx, %rax
    jae  .Ldot_store
    vmovsd (%r12,%rax,8), %xmm1
    vmulsd (%r15,%rax,8), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    inc  %rax
    jmp  .Ldot_tail
.Ldot_store:
    vmovsd %xmm0, (%r14)
    add  $8, %r14

    # s[j] += r[i] * A[i][j]
    vbroadcastsd (%rbp), %ymm2       # ymm2 = r[i]
    xor  %eax, %eax                  # j = 0
.Ls_vec:
    mov  %rbx, %r10
    sub  %rax, %r10
    cmp  $4, %r10
    jl   .Ls_tail
    vmovupd (%r13,%rax,8), %ymm1     # s[j..j+3]
    vmovupd (%r12,%rax,8), %ymm3     # A[i][j..j+3]
    vmulpd %ymm2, %ymm3, %ymm4
    vaddpd %ymm4, %ymm1, %ymm1
    vmovupd %ymm1, (%r13,%rax,8)
    add  $4, %rax
    jmp  .Ls_vec
.Ls_tail:
    cmp  %rbx, %rax
    jae  .Ls_done
    vmovsd (%r12,%rax,8), %xmm3
    vmulsd %xmm2, %xmm3, %xmm3       # xmm2 lane 0 = r[i]
    vaddsd (%r13,%rax,8), %xmm3, %xmm3
    vmovsd %xmm3, (%r13,%rax,8)
    inc  %rax
    jmp  .Ls_tail
.Ls_done:
    lea  (%r12,%rbx,8), %r12         # advance A to next row
    add  $8, %rbp                    # advance r
    dec  %r11
    jnz  .Lrow_loop

    vzeroupper
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret
.Lend_bicg:
    .size bicg, .Lend_bicg - bicg
