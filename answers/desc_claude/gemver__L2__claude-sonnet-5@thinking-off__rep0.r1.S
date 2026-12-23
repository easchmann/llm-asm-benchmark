# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# SysV AMD64 args:
#   rdi = n
#   xmm0 = alpha
#   xmm1 = beta
#   rsi = A
#   rdx = u1
#   rcx = v1
#   r8  = u2
#   r9  = v2
#   stack: w, x, y, z

.text
.globl gemver
.type gemver,@function
gemver:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    # 6 pushes = 48 bytes + 8 (return addr) = 56 bytes from caller's rsp.
    # Caller rsp was 16-aligned before call; after call, rsp%16==8.
    # After 6 pushes (48 bytes), rsp%16 == 8 still. Push one more to align.
    push %r10
    # now 7 pushes = 56 bytes, rsp%16 == 0

    # Stack args before our pushes (relative to original rsp at entry, i.e. rsp right after 'call'):
    #   [rsp+8]  = w
    #   [rsp+16] = x
    #   [rsp+24] = y
    #   [rsp+32] = z
    # We've pushed 7 regs = 56 bytes, so now:
    #   w at [rsp+56+8]  = [rsp+64]
    #   x at [rsp+56+16] = [rsp+72]
    #   y at [rsp+56+24] = [rsp+80]
    #   z at [rsp+56+32] = [rsp+88]

    movq 64(%rsp), %r12   # w
    movq 72(%rsp), %r13   # x
    movq 80(%rsp), %r14   # y
    movq 88(%rsp), %rbp   # z

    test %rdi, %rdi
    jle .Ldone

    mov %rdi, %r15        # r15 = n (persistent)

    vbroadcastsd %xmm0, %ymm14   # alpha
    vbroadcastsd %xmm1, %ymm15   # beta

    # Save A, u1, v1, u2, v2 to stable locations since rsi/rdx/rcx/r8/r9 will be
    # needed and we have limited regs. We'll keep:
    #   rsi = A (unchanged, callee-saved not required, but we must not clobber it)
    #   rdx = u1
    #   rcx = v1
    #   r8  = u2
    #   r9  = v2
    # These are all caller-saved regs but we don't call anything, so they're safe
    # as long as we don't overwrite them ourselves. We'll use rax, rbx, r10, r11
    # as scratch/index registers.

    #########################################################
    # Step 1: A = A + u1*v1^T + u2*v2^T
    #########################################################
    xor %rbx, %rbx           # rbx = i = 0
.Lstep1_outer:
    cmp %r15, %rbx
    jge .Lstep1_done

    mov %rbx, %rax
    imul %r15, %rax
    shl $3, %rax
    lea (%rsi, %rax), %r10    # r10 = row pointer A[i*n]

    vmovsd (%rdx, %rbx, 8), %xmm2
    vbroadcastsd %xmm2, %ymm2   # u1[i]
    vmovsd (%r8, %rbx, 8), %xmm3
    vbroadcastsd %xmm3, %ymm3   # u2[i]

    xor %r11, %r11             # j = 0
.Lstep1_inner:
    mov %r15, %rax
    sub %r11, %rax
    cmp $4, %rax
    jl .Lstep1_scalar_tail

    vmovupd (%rcx, %r11, 8), %ymm4     # v1[j..j+3]
    vmovupd (%r9, %r11, 8), %ymm5      # v2[j..j+3]
    vmulpd %ymm2, %ymm4, %ymm6
    vmulpd %ymm3, %ymm5, %ymm7
    vaddpd %ymm6, %ymm7, %ymm8
    vmovupd (%r10, %r11, 8), %ymm9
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
    # for i: acc[j] += A[i*n+j]*y[i]
    # then x[j] = x[j] + beta*acc[j] + z[j]
    #########################################################

    # Allocate n*8 bytes (rounded up to 32) on stack for acc.
    mov %r15, %rax
    shl $3, %rax
    add $31, %rax
    and $-32, %rax
    sub %rax, %rsp
    mov %rsp, %r9                # r9 = acc pointer (v2 no longer needed)

    # zero acc
    vxorpd %ymm0, %ymm0, %ymm0
    xor %r10, %r10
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
    lea (%rsi, %rax), %r10        # row pointer A[i*n]

    vmovsd (%r14, %rbx, 8), %xmm1  # y[i]
    vbroadcastsd %xmm1, %ymm1

    xor %r11, %r11                # j = 0
.Lstep2_inner:
    mov %r15, %rax
    sub %r11, %rax
    cmp $4, %rax
    jl .Lstep2_scalar_tail

    vmovupd (%r10, %r11, 8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm3
    vmovupd (%r9, %r11, 8), %ymm4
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

    # x[j] = x[j] + beta*acc[j] + z[j]
    xor %r11, %r11
.Lstep2_combine:
    mov %r15, %rax
    sub %r11, %rax
    cmp $4, %rax
    jl .Lstep2_combine_tail

    vmovupd (%r9, %r11, 8), %ymm2
    vmulpd %ymm15, %ymm2, %ymm3
    vmovupd (%rbp, %r11, 8), %ymm4
    vaddpd %ymm4, %ymm3, %ymm4
    vmovupd (%r13, %r11, 8), %ymm5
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
    #########################################################

    xor %rbx, %rbx                # i = 0
.Lstep3_outer:
    cmp %r15, %rbx
    jge .Lstep3_done

    mov %rbx, %rax
    imul %r15, %rax
    shl $3, %rax
    lea (%rsi, %rax), %r10        # row pointer

    vxorpd %ymm0, %ymm0, %ymm0
    xor %r11, %r11                # j = 0
.Lstep3_inner:
    mov %r15, %rax
    sub %r11, %rax
    cmp $4, %rax
    jl .Lstep3_reduce_prepare

    vmovupd (%r10, %r11, 8), %ymm2
    vmovupd (%r13, %r11, 8), %ymm3
    vmulpd %ymm2, %ymm3, %ymm4
    vaddpd %ymm0, %ymm4, %ymm0
    add $4, %r11
    jmp .Lstep3_inner

.Lstep3_reduce_prepare:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm0, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1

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
    vmulsd %xmm14, %xmm1, %xmm2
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
