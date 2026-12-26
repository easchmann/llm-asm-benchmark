# void spmv(long nrows, long ncols, const long *rowptr, const long *col, const double *val, const double *x, double *y)
#
# Args (System V AMD64):
#   rdi = nrows
#   rsi = ncols (unused in computation)
#   rdx = rowptr
#   rcx = col
#   r8  = val
#   r9  = x
#   [rsp+8] (after prologue) -> we need y from stack (7th arg)
#
# We'll save y into a callee-saved register.

.text
.globl spmv
.type spmv, @function
spmv:
    # Save registers we use
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp

    # y is the 7th integer argument -> passed on the stack
    # Stack layout at entry (before our pushes): [rsp+0] = return addr, [rsp+8] = y
    # After 6 pushes (48 bytes), y is at [rsp + 48 + 8] = [rsp+56]
    mov 56(%rsp), %rbp        # rbp = y

    mov %rdi, %r12            # r12 = nrows
    mov %rdx, %r13            # r13 = rowptr
    mov %rcx, %r14            # r14 = col
    mov %r8,  %r15            # r15 = val
    mov %r9,  %rbx            # rbx = x

    xor %r10, %r10            # r10 = i = 0 (row index)

    test %r12, %r12
    jle .Ldone

.Lrow_loop:
    # load rowptr[i] and rowptr[i+1]
    mov (%r13,%r10,8), %r8      # r8 = start = rowptr[i]
    mov 8(%r13,%r10,8), %r9     # r9 = end   = rowptr[i+1]

    vxorpd %ymm0, %ymm0, %ymm0   # accumulator vector (4 doubles)
    vxorpd %xmm1, %xmm1, %xmm1   # scalar leftover accumulator

    mov %r8, %rax                # rax = j (current nonzero index)
    mov %r9, %rcx                # rcx = end
    sub %rax, %rcx                # rcx = count = end - start
    jle .Lrow_done_init           # if count <= 0, row is empty

    # Process 4 at a time
    mov %rcx, %rdx
    and $-4, %rdx                 # rdx = count rounded down to multiple of 4
    xor %r11, %r11                # r11 = loop counter (offset) = 0

    test %rdx, %rdx
    jz .Lrow_tail

.Lrow_vec_loop:
    # current nz index = rax + r11
    lea (%rax,%r11), %r8d         # not used, placeholder removed below
    mov %rax, %r8
    add %r11, %r8                 # r8 = j = start + offset

    # load 4 column indices
    mov (%r14,%r8,8), %rdi
    mov 8(%r14,%r8,8), %rsi
    mov 16(%r14,%r8,8), %r9d
    # need full 64-bit regs; reuse carefully
    movslq %r9d, %r9              # not correct approach; redo below

    jmp .Lrow_vec_loop_fixed

.Lrow_vec_loop_fixed:
    mov %rax, %r8
    add %r11, %r8

    mov (%r14,%r8,8), %rdi        # col[j+0]
    mov 8(%r14,%r8,8), %rsi       # col[j+1]
    mov 16(%r14,%r8,8), %r9       # col[j+2]
    mov 24(%r14,%r8,8), %rdx      # col[j+3]

    vmovupd (%r15,%r8,8), %ymm2   # val[j..j+3]

    vmovsd (%rbx,%rdi,8), %xmm3
    vmovsd (%rbx,%rsi,8), %xmm4
    vmovsd (%rbx,%r9,8), %xmm5
    vmovsd (%rbx,%rdx,8), %xmm6

    vunpcklpd %xmm4, %xmm3, %xmm3   # xmm3 = [x[c0], x[c1]]
    vunpcklpd %xmm6, %xmm5, %xmm5   # xmm5 = [x[c2], x[c3]]
    vinsertf128 $1, %xmm5, %ymm3, %ymm3  # ymm3 = [x[c0],x[c1],x[c2],x[c3]]

    vmulpd %ymm2, %ymm3, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0

    add $4, %r11
    cmp %rdx, %rdx                 # dummy to keep flags path safe (not used)
    mov %r11, %r8
    cmp %rdx, %r8                  # placeholder removed below
    jmp .Lrow_vec_check

.Lrow_vec_check:
    cmp %r11, %rdx
    jg .Lrow_vec_loop_fixed

.Lrow_tail:
    # horizontal sum of ymm0 into xmm1 (scalar) accumulator start
    vextractf128 $1, %ymm0, %xmm2
    vaddpd %xmm2, %xmm0, %xmm0      # xmm0 low = sum of pairs (2 doubles)
    vhaddpd %xmm0, %xmm0, %xmm0     # xmm0[0] = total sum of 4
    vmovsd %xmm0, %xmm1             # xmm1 = running scalar sum

    # process remaining (count - rdx) elements one by one
    mov %r11, %r8                  # r8 = offset = rdx (vector count done)
.Lrow_scalar_loop:
    cmp %rcx, %r8
    jge .Lrow_done
    mov %rax, %r9
    add %r8, %r9                   # r9 = j
    mov (%r14,%r9,8), %rdi         # col[j]
    vmovsd (%r15,%r9,8), %xmm2     # val[j]
    vmovsd (%rbx,%rdi,8), %xmm3    # x[col[j]]
    vmulsd %xmm3, %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    inc %r8
    jmp .Lrow_scalar_loop

.Lrow_done_init:
    vxorpd %xmm1, %xmm1, %xmm1

.Lrow_done:
    vmovsd %xmm1, (%rbp,%r10,8)    # y[i] = sum

    inc %r10
    cmp %r12, %r10
    jl .Lrow_loop

.Ldone:
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.size spmv, .-spmv
