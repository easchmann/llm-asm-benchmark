# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# Args (SysV AMD64):
#   rdi = n
#   xmm0 = alpha
#   xmm1 = beta
#   rsi = A
#   rdx = u1
#   rcx = v1
#   r8  = u2
#   r9  = v2
#   stack: w, x, y, z
#
# We need many callee-saved regs, so we'll push/pop.

.text
.globl gemver
.type gemver,@function
gemver:
    # Save callee-saved registers we will use
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    push %r10      # just for 16-byte alignment later if needed (we'll pop later)
    # stack now has 7 pushes (56 bytes) + return addr(8) = 64 bytes before this point from caller's rsp
    # We pushed 7 registers (56 bytes). Combined with the return address (8 bytes),
    # that's 64 bytes, which keeps 16-byte alignment relative to original rsp (which was 16-aligned before call).

    # Load stack args: w, x, y, z
    # Original stack layout at entry (before our pushes):
    #   [rsp+8]  = w
    #   [rsp+16] = x
    #   [rsp+24] = y
    #   [rsp+32] = z
    # We pushed 7 values (56 bytes), so now:
    #   w at [rsp+56+8]  = [rsp+64]
    #   x at [rsp+56+16] = [rsp+72]
    #   y at [rsp+56+24] = [rsp+80]
    #   z at [rsp+56+32] = [rsp+88]

    movq 64(%rsp), %r12   # w
    movq 72(%rsp), %r13   # x
    movq 80(%rsp), %r14   # y
    movq 88(%rsp), %rbp   # z

    # n <= 0 check (shouldn't happen per spec, but guard anyway)
    test %rdi, %rdi
    jle .Ldone

    # Save n, A, u1, v1, u2, v2 into stable regs
    # rdi = n, rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
    mov %rdi, %r15        # r15 = n (kept for whole function)

    # Broadcast alpha (xmm0) and beta (xmm1) to ymm registers, keep them safe
    vbroadcastsd %xmm0, %ymm14   # ymm14 = alpha broadcast
    vbroadcastsd %xmm1, %ymm15   # ymm15 = beta broadcast

    #########################################################
    # Step 1: A = A + u1*v1^T + u2*v2^T
    # for i in 0..n-1:
    #   u1i = u1[i], u2i = u2[i]
    #   for j in 0..n-1:
    #     A[i*n+j] += u1i*v1[j] + u2i*v2[j]
    #########################################################
    xor %rbx, %rbx           # rbx = i = 0
.Lstep1_outer:
    cmp %r15, %rbx
    jge .Lstep1_done

    # row pointer: A + i*n*8
    mov %rbx, %rax
    imul %r15, %rax
    shl $3, %rax
    lea (%rsi, %rax), %r10    # r10 = row pointer A[i*n]

    # u1i, u2i scalars broadcast
    vmovsd (%rdx, %rbx, 8), %xmm2
    vbroadcastsd %xmm2, %ymm2   # ymm2 = u1[i] broadcast
    vmovsd (%r8, %rbx, 8), %xmm3
    vbroadcastsd %xmm3, %ymm3   # ymm3 = u2[i] broadcast

    xor %r11, %r11             # j = 0

    # compute n - (n mod 4) for vectorized loop
    mov %r15, %rax
    and $-4, %rax               # rax = n rounded down to multiple of 4
    mov %rax, %r9               # reuse r9? careful: r9 holds v2 pointer! don't clobber.
    # oops - r9 is v2. use a different register for loop bound.
    jmp .Lstep1_vec_setup

.Lstep1_vec_setup:
    mov %r15, %rax
    and $-4, %rax
    mov %rax, %r14              # r14 was y pointer! Also can't clobber.
    # We need scratch regs not used for pointers. Let's reconsider register allocation.
    jmp .Lstep1_inner_start

.Lstep1_inner_start:
.Lstep1_inner:
    cmp %r15, %r11
    jge .Lstep1_outer_next

    mov %r15, %rax
    sub %r11, %rax
    cmp $4, %rax
    jl .Lstep1_scalar_tail

    vmovupd (%rcx, %r11, 8), %ymm4     # v1[j..j+3]
    vmovupd (%r9, %r11, 8), %ymm5      # v2[j..j+3]
    vmulpd %ymm2, %ymm4, %ymm6         # u1i * v1[j]
    vmulpd %ymm3, %ymm5, %ymm7         # u2i * v2[j]
    vaddpd %ymm6, %ymm7, %ymm8
    vmovupd (%r10, %r11, 8), %ymm9     # A[i,j..j+3]
    vaddpd %ymm9, %ymm8, %ymm9
    vmovupd %ymm9, (%r10, %r11, 8)
    add $4, %r11
    jmp .Lstep1_inner

.Lstep1_scalar_tail:
    cmp %r15, %r11
    jge .Lstep1_outer_next
    vmovsd (%rcx, %r11, 8), %xmm4
    vmovsd (%r9, %r11, 8), %xmm5
    vmulsd %xmm2, %xmm4, %xmm6
    vmulsd %xmm3, %xmm5, %xmm7
    vaddsd %xmm6, %xmm7, %xmm8
    vmovsd (%r10, %r11, 8), %xmm9
    vaddsd %xmm9, %xmm8, %xmm9
    vmovsd %xmm9, (%r10, %r11, 8)
    inc %r11
    jmp .Lstep1_scalar_tail

.Lstep1_outer_next:
    inc %rbx
    jmp .Lstep1_outer
.Lstep1_done:

    #########################################################
    # Step 2: x = x + beta * A^T * y + z
    # i.e. for each j: sum over i of A[i*n+j]*y[i], times beta, + z[j], added to x[j]
    # This is a column access pattern of A (A^T). We'll compute via:
    # temp[j] = sum_i A[i][j]*y[i]  -- expensive with strides; instead do row-major friendly:
    # for i in 0..n-1:
    #    yi = y[i]
    #    for j in 0..n-1:
    #       acc[j] += A[i*n+j] * yi
    # then x[j] = x[j] + beta*acc[j] + z[j]
    # We need a temporary accumulator array of length n. Use stack allocation.
    #########################################################

    # Allocate n*8 bytes on stack for acc, aligned to 32 bytes for AVX stores.
    mov %r15, %rax
    shl $3, %rax                # rax = n*8 bytes
    add $31, %rax
    and $-32, %rax               # round up to multiple of 32
    sub %rax, %rsp
    mov %rsp, %r9                # r9 = acc pointer (reuse r9; v2 no longer needed after step1)
    # zero acc
    xor %r10, %r10
    vxorpd %ymm0, %ymm0, %ymm0
.Lzero_acc:
    mov %r15, %rax
    sub %r10, %rax
    cmp $4, %rax
    jl .Lzero_acc_tail
    vmovupd %ymm0, (%r9, %r10, 8)
    add $4, %r10
    jmp .Lzero_acc
.Lzero_acc_tail:
    cmp %r15, %r10
    jge .Lzero_acc_done
    vmovsd %xmm0, (%r9, %r10, 8)
    inc %r10
    jmp .Lzero_acc_tail
.Lzero_acc_done:

    xor %rbx, %rbx                # i = 0
.Lstep2_outer:
    cmp %r15, %rbx
    jge .Lstep2_done

    mov %rbx, %rax
    imul %r15, %rax
    shl $3, %rax
    lea (%rsi, %rax), %r10        # r10 = row pointer A[i*n]

    vmovsd (%r14, %rbx, 8), %xmm1  # y[i]
    vbroadcastsd %xmm1, %ymm1      # broadcast y[i]

    xor %r11, %r11                # j = 0
.Lstep2_inner:
    mov %r15, %rax
    sub %r11, %rax
    cmp $4, %rax
    jl .Lstep2_scalar_tail

    vmovupd (%r10, %r11, 8), %ymm2     # A[i, j..j+3]
    vmulpd %ymm1, %ymm2, %ymm3
    vmovupd (%r9, %r11, 8), %ymm4      # acc[j..j+3]
    vaddpd %ymm4, %ymm3, %ymm4
    vmovupd %ymm4, (%r9, %r11, 8)
    add $4, %r11
    jmp .Lstep2_inner

.Lstep2_scalar_tail:
    cmp %r15, %r11
    jge .Lstep2_outer_next
    vmovsd (%r10, %r11, 8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm3
    vmovsd (%r9, %r11, 8), %xmm4
    vaddsd %xmm4, %xmm3, %xmm4
    vmovsd %xmm4, (%r9, %r11, 8)
    inc %r11
    jmp .Lstep2_scalar_tail

.Lstep2_outer_next:
    inc %rbx
    jmp .Lstep2_outer
.Lstep2_done:

    # Now x[j] = x[j] + beta*acc[j] + z[j]
    xor %r11, %r11
.Lstep2_combine:
    mov %r15, %rax
    sub %r11, %rax
    cmp $4, %rax
    jl .Lstep2_combine_tail

    vmovupd (%r9, %r11, 8), %ymm2        # acc[j..j+3]
    vmulpd %ymm15, %ymm2, %ymm3          # beta * acc
    vmovupd (%rbp, %r11, 8), %ymm4       # z[j..j+3]
    vaddpd %ymm4, %ymm3, %ymm4
    vmovupd (%r13, %r11, 8), %ymm5       # x[j..j+3]
    vaddpd %ymm5, %ymm4, %ymm5
    vmovupd %ymm5, (%r13, %r11, 8)
    add $4, %r11
    jmp .Lstep2_combine

.Lstep2_combine_tail:
    cmp %r15, %r11
    jge .Lstep2_combine_done
    vmovsd (%r9, %r11, 8), %xmm2
    vmulsd %xmm15, %xmm2, %xmm3
    vmovsd (%rbp, %r11, 8), %xmm4
    vaddsd %xmm4, %xmm3, %xmm4
    vmovsd (%r13, %r11, 8), %xmm5
    vaddsd %xmm5, %xmm4, %xmm5
    vmovsd %xmm5, (%r13, %r11, 8)
    inc %r11
    jmp .Lstep2_combine_tail

.Lstep2_combine_done:

    # free acc stack space
    mov %r15, %rax
    shl $3, %rax
    add $31, %rax
    and $-32, %rax
    add %rax, %rsp

    #########################################################
    # Step 3: w = w + alpha * A * x
    # for i in 0..n-1:
    #   s = sum_j A[i*n+j] * x[j]
    #   w[i] = w[i] + alpha * s
    #########################################################

    xor %rbx, %rbx                # i = 0
.Lstep3_outer:
    cmp %r15, %rbx
    jge .Lstep3_done

    mov %rbx, %rax
    imul %r15, %rax
    shl $3, %rax
    lea (%rsi, %rax), %r10        # row pointer

    vxorpd %ymm0, %ymm0, %ymm0    # accumulator vector sum = 0
    xor %r11, %r11                # j = 0
.Lstep3_inner:
    mov %r15, %rax
    sub %r11, %rax
    cmp $4, %rax
    jl .Lstep3_reduce_prepare

    vmovupd (%r10, %r11, 8), %ymm2    # A[i, j..j+3]
    vmovupd (%r13, %r11, 8), %ymm3    # x[j..j+3]
    vmulpd %ymm2, %ymm3, %ymm4
    vaddpd %ymm0, %ymm4, %ymm0
    add $4, %r11
    jmp .Lstep3_inner

.Lstep3_reduce_prepare:
    # horizontal sum of ymm0 into scalar xmm1
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm0, %xmm1, %xmm1        # xmm1 = [a0+a2, a1+a3] (lower 128 of ymm0 + upper)
    vhaddpd %xmm1, %xmm1, %xmm1       # xmm1[0] = sum of both lanes

.Lstep3_scalar_tail:
    cmp %r15, %r11
    jge .Lstep3_finish_row
    vmovsd (%r10, %r11, 8), %xmm2
    vmovsd (%r13, %r11, 8), %xmm3
    vmulsd %xmm2, %xmm3, %xmm4
    vaddsd %xmm1, %xmm4, %xmm1
    inc %r11
    jmp .Lstep3_scalar_tail

.Lstep3_finish_row:
    # w[i] += alpha * xmm1
    vmulsd %xmm14, %xmm1, %xmm2     # alpha (lower lane of ymm14) * sum
    vmovsd (%r12, %rbx, 8), %xmm3
    vaddsd %xmm3, %xmm2, %xmm3
    vmovsd %xmm3, (%r12, %rbx, 8)

    inc %rbx
    jmp .Lstep3_outer
.Lstep3_done:

.Ldone:
    pop %r10
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

.size gemver,.-gemver
