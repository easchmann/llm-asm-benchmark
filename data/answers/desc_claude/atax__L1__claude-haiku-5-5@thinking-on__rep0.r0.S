# void atax(long m, long n, const double *A, const double *x,
#           double *y, double *tmp)
#
# SysV AMD64 arguments:
#   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
#
# Register usage:
#   r12 = i (row index)
#   r13 = pointer to row i of A
#   r14 = row stride in bytes (n * 8)
#   rax = j (column index)
#   rbx = temporary for bound checks
#   xmm1/ymm1 = dot-product accumulator, then t = tmp[i]
#   ymm3 = broadcast of t

    .text
    .globl atax
    .type atax, @function
atax:
    push %rbx
    push %r12
    push %r13
    push %r14

    mov  %rdx, %r13              # r13 = A (current row pointer)
    mov  %rsi, %r14
    shl  $3, %r14                # r14 = n * 8 (row stride in bytes)

    # ---- set y[0..n-1] = 0 ----
    vxorpd %ymm0, %ymm0, %ymm0
    xor  %eax, %eax
.Lzero_vec:
    lea  4(%rax), %rbx
    cmp  %rsi, %rbx
    ja   .Lzero_tail
    vmovupd %ymm0, (%r8,%rax,8)
    add  $4, %rax
    jmp  .Lzero_vec
.Lzero_tail:
    cmp  %rsi, %rax
    jae  .Lzero_done
    vmovsd %xmm0, (%r8,%rax,8)
    inc  %rax
    jmp  .Lzero_tail
.Lzero_done:

    # ---- for each row i ----
    xor  %r12d, %r12d            # i = 0
.Lrow:
    cmp  %rdi, %r12
    jae  .Ldone

    # Phase 1: t = sum_j A[i][j] * x[j]
    vxorpd %ymm1, %ymm1, %ymm1
    xor  %eax, %eax
.Ldot_vec:
    lea  4(%rax), %rbx
    cmp  %rsi, %rbx
    ja   .Ldot_reduce
    vmovupd (%r13,%rax,8), %ymm2
    vmulpd  (%rcx,%rax,8), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    add  $4, %rax
    jmp  .Ldot_vec
.Ldot_reduce:
    # Horizontal sum of ymm1 into xmm1 low lane
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
.Ldot_tail:
    cmp  %rsi, %rax
    jae  .Ldot_done
    vmovsd (%r13,%rax,8), %xmm2
    vmulsd (%rcx,%rax,8), %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    inc  %rax
    jmp  .Ldot_tail
.Ldot_done:
    vmovsd %xmm1, (%r9,%r12,8)   # tmp[i] = t

    # Phase 2: y[j] += A[i][j] * t
    vbroadcastsd %xmm1, %ymm3
    xor  %eax, %eax
.Lupd_vec:
    lea  4(%rax), %rbx
    cmp  %rsi, %rbx
    ja   .Lupd_tail
    vmovupd (%r13,%rax,8), %ymm2
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  (%r8,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r8,%rax,8)
    add  $4, %rax
    jmp  .Lupd_vec
.Lupd_tail:
    cmp  %rsi, %rax
    jae  .Lrow_next
    vmovsd (%r13,%rax,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd (%r8,%rax,8), %xmm2, %xmm2
    vmovsd %xmm2, (%r8,%rax,8)
    inc  %rax
    jmp  .Lupd_tail

.Lrow_next:
    add  %r14, %r13              # advance to next row of A
    inc  %r12
    jmp  .Lrow

.Ldone:
    vzeroupper
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    ret
    .size atax, .-atax

    .section .note.GNU-stack,"",@progbits
