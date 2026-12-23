# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# System V AMD64 calling convention:
#   rdi = nrows, rsi = ncols (unused), rdx = rowptr, rcx = col,
#   r8 = val, r9 = x, y passed on stack (7th arg).

.text
.globl spmv
.type spmv, @function
spmv:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp

    # After 6 pushes (48 bytes) + return address (8 bytes), y is at [rsp+56]
    mov 56(%rsp), %rbp        # rbp = y

    mov %rdi, %r12            # r12 = nrows
    mov %rdx, %r13            # r13 = rowptr
    mov %rcx, %r14            # r14 = col
    mov %r8,  %r15            # r15 = val
    mov %r9,  %rbx            # rbx = x

    xor %r10, %r10            # r10 = i = 0

    test %r12, %r12
    jle .Ldone

.Lrow_loop:
    mov (%r13,%r10,8), %rax     # rax = start = rowptr[i]
    mov 8(%r13,%r10,8), %rcx    # rcx = end   = rowptr[i+1]
    sub %rax, %rcx               # rcx = count

    vxorpd %ymm0, %ymm0, %ymm0   # vector accumulator = 0

    cmp $0, %rcx
    jle .Lrow_done_init

    mov %rcx, %r9                 # r9 = count
    and $-4, %r9                  # r9 = vec_count (multiple of 4)
    xor %r11, %r11                # r11 = offset = 0

    test %r9, %r9
    jz .Lrow_tail

.Lrow_vec_loop:
    lea (%rax,%r11), %r8          # r8 = j = start + offset

    mov (%r14,%r8,8), %rdi        # col[j+0]
    mov 8(%r14,%r8,8), %rsi       # col[j+1]
    mov 16(%r14,%r8,8), %rdx      # col[j+2]
    push %rax                     # save 'start' (rax will be reused)
    mov 24(%r14,%r8,8), %rax      # col[j+3]

    vmovupd (%r15,%r8,8), %ymm2   # val[j..j+3]

    vmovsd (%rbx,%rdi,8), %xmm3   # x[c0]
    vmovsd (%rbx,%rsi,8), %xmm4   # x[c1]
    vmovsd (%rbx,%rdx,8), %xmm5   # x[c2]
    vmovsd (%rbx,%rax,8), %xmm6   # x[c3]

    pop %rax                      # restore 'start'

    vunpcklpd %xmm4, %xmm3, %xmm3   # [x c0, x c1]
    vunpcklpd %xmm6, %xmm5, %xmm5   # [x c2, x c3]
    vinsertf128 $1, %xmm5, %ymm3, %ymm3

    vmulpd %ymm2, %ymm3, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0

    add $4, %r11
    cmp %r9, %r11
    jl .Lrow_vec_loop

.Lrow_tail:
    vextractf128 $1, %ymm0, %xmm2
    vaddpd %xmm2, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovapd %xmm0, %xmm1            # xmm1 = scalar running sum

    mov %r11, %r8                   # r8 = offset (start of scalar tail)
.Lrow_scalar_loop:
    cmp %rcx, %r8
    jge .Lrow_done
    lea (%rax,%r8), %r9             # r9 = j
    mov (%r14,%r9,8), %rdi          # col[j]
    vmovsd (%r15,%r9,8), %xmm2      # val[j]
    vmovsd (%rbx,%rdi,8), %xmm3     # x[col[j]]
    vmulsd %xmm3, %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    inc %r8
    jmp .Lrow_scalar_loop

.Lrow_done_init:
    vxorpd %xmm1, %xmm1, %xmm1

.Lrow_done:
    vmovsd %xmm1, (%rbp,%r10,8)     # y[i] = sum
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
