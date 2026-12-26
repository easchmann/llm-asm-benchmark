.section .text
.globl bicg
.type bicg, @function
bicg:
    # Load 7th argument (r) from stack (8(%rsp) on entry)
    mov     8(%rsp), %r10            # r10 = r

    # Save callee-saved registers we will use
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Arguments:
    # rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p
    mov     %rdi, %r15               # r15 = m (original)
    lea     (,%rdi,8), %r12          # r12 = row_stride = m * 8
    mov     %rdi, %r13
    and     $~3, %r13                # r13 = m4 = m & -4 (largest multiple of 4 <= m)
    xor     %r14, %r14               # r14 = i = 0
    mov     %rdx, %r11               # r11 = row_ptr = A

.Louter_loop:
    cmp     %r14, %rsi               # compare i with n
    jge     .Lend_outer

    # Load r[i] and broadcast to ymm2
    vmovsd  (%r10, %r14, 8), %xmm7   # xmm7 = r[i]
    vbroadcastsd %xmm7, %ymm2        # ymm2 = [r_i, r_i, r_i, r_i]

    # Initialize accumulators for q[i]
    vxorpd  %ymm4, %ymm4, %ymm4      # ymm4 = vector part of q_acc
    vxorpd  %xmm8, %xmm8, %xmm8      # xmm8 = scalar remainder part of q_acc

    # Vectorized inner loop (step 4)
    xor     %rdi, %rdi               # rdi = j = 0
.Linner_vec:
    cmp     %r13, %rdi
    jge     .Linner_vec_end

    vmovupd (%r11, %rdi, 8), %ymm0   # load 4 doubles from row
    vmovupd (%r9, %rdi, 8), %ymm1    # load 4 doubles from p
    vmulpd  %ymm1, %ymm0, %ymm5      # ymm5 = row * p
    vaddpd  %ymm5, %ymm4, %ymm4      # q_acc_vector += ymm5

    vmovupd (%rcx, %rdi, 8), %ymm3   # load 4 doubles from s
    vmulpd  %ymm2, %ymm0, %ymm0      # ymm0 = row * r_i
    vaddpd  %ymm0, %ymm3, %ymm3      # s += row * r_i
    vmovupd %ymm3, (%rcx, %rdi, 8)   # store updated s

    add     $4, %rdi
    jmp     .Linner_vec
.Linner_vec_end:

    # Scalar remainder loop
    mov     %r15, %rax               # rax = m
.Linner_rem:
    cmp     %rax, %rdi
    jge     .Linner_rem_end

    vmovsd  (%r11, %rdi, 8), %xmm0   # row_j
    vmovsd  (%r9, %rdi, 8), %xmm1    # p_j
    vmulsd  %xmm1, %xmm0, %xmm2      # xmm2 = row_j * p_j
    vaddsd  %xmm2, %xmm8, %xmm8      # q_acc_scalar += xmm2

    # Update s: s[j] += row_j * r_i
    vmulsd  %xmm7, %xmm0, %xmm2      # xmm2 = row_j * r_i
    vmovsd  (%rcx, %rdi, 8), %xmm3   # load s_j
    vaddsd  %xmm2, %xmm3, %xmm3      # s_j += row_j * r_i
    vmovsd  %xmm3, (%rcx, %rdi, 8)   # store s_j

    inc     %rdi
    jmp     .Linner_rem
.Linner_rem_end:

    # Horizontal sum of ymm4 (4 partial sums) into xmm4
    vextractf128 $1, %ymm4, %xmm6    # high 128 bits
    vaddpd  %xmm6, %xmm4, %xmm4      # add high to low
    vhaddpd %xmm4, %xmm4, %xmm4      # sum the two doubles
    vaddsd  %xmm8, %xmm4, %xmm4      # add scalar remainder

    # Store q[i]
    vmovsd  %xmm4, (%r8, %r14, 8)

    # Advance to next row
    add     %r12, %r11               # row_ptr += row_stride
    inc     %r14                     # i++
    jmp     .Louter_loop

.Lend_outer:
    # Restore callee-saved registers
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    ret

.size bicg, .-bicg
