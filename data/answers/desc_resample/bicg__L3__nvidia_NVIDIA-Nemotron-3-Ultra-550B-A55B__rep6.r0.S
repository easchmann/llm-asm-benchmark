.section .text
.globl bicg
.type bicg, @function
.align 16
bicg:
    # Load 7th argument (r) from stack before any pushes
    mov 8(%rsp), %r10          # r10 = r_base

    # Save callee-saved registers we will use as scratch
    push %rbx
    push %r12

    # Register assignment:
    # rdi = m, rsi = n, rdx = A_base, rcx = s_base, r8 = q_base, r9 = p_base
    # r10 = r_base (loaded above), r11 = stride, rax = row_ptr, rbx = vec_count, r12 = byte offset

    mov %rdx, %rax             # rax = row_ptr = A_base
    mov %rdi, %r11             # r11 = m
    shl $3, %r11               # r11 = stride = m * 8

    mov %rdi, %rbx
    shr $2, %rbx               # rbx = vec_count = m / 4

    # Zero s array
    vxorpd %ymm0, %ymm0, %ymm0
    mov %rcx, %r12             # r12 = s_current
    mov %rbx, %rdx             # rdx = vec_count (copy)
    test %rdx, %rdx
    jz .Lzero_rem
.Lzero_vec:
    vmovupd %ymm0, (%r12)
    add $32, %r12
    dec %rdx
    jnz .Lzero_vec
.Lzero_rem:
    mov %rdi, %rdx
    and $3, %rdx               # remainder = m % 4
    test %rdx, %rdx
    jz .Lzero_done
    vxorpd %xmm0, %xmm0, %xmm0
.Lzero_rem_loop:
    vmovsd %xmm0, (%r12)
    add $8, %r12
    dec %rdx
    jnz .Lzero_rem_loop
.Lzero_done:

    # Main row loop
    test %rsi, %rsi
    jz .Lend
.Lrow_loop:
    # Broadcast r_i
    vmovsd (%r10), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # Zero q accumulator (vector and scalar)
    vxorpd %ymm4, %ymm4, %ymm4
    vxorpd %xmm5, %xmm5, %xmm5

    # Vectorized column loop
    xor %r12, %r12             # r12 = byte offset = 0
    mov %rbx, %rdx             # rdx = vec_count
    test %rdx, %rdx
    jz .Lcol_rem
.Lcol_vec:
    vmovupd (%rax, %r12), %ymm0        # load A[i, j:j+3]
    vmovupd (%rcx, %r12), %ymm2        # load s[j:j+3]
    vmulpd %ymm1, %ymm0, %ymm3         # A * r_i
    vaddpd %ymm3, %ymm2, %ymm2         # s += A*r_i
    vmovupd %ymm2, (%rcx, %r12)        # store s
    vmovupd (%r9, %r12), %ymm3         # load p[j:j+3]
    vmulpd %ymm0, %ymm3, %ymm3         # A * p
    vaddpd %ymm3, %ymm4, %ymm4         # q_vec += A*p
    add $32, %r12
    dec %rdx
    jnz .Lcol_vec

.Lcol_rem:
    # Scalar remainder loop
    mov %rdi, %rdx
    and $3, %rdx               # remainder count
    test %rdx, %rdx
    jz .Lcol_done
.Lcol_scalar:
    vmovsd (%rax, %r12), %xmm0         # A_ij
    vmovsd (%rcx, %r12), %xmm2         # s_j
    vmulsd %xmm1, %xmm0, %xmm3         # A_ij * r_i
    vaddsd %xmm3, %xmm2, %xmm2         # s_j += ...
    vmovsd %xmm2, (%rcx, %r12)         # store s_j
    vmovsd (%r9, %r12), %xmm3          # p_j
    vmulsd %xmm0, %xmm3, %xmm3         # A_ij * p_j
    vaddsd %xmm3, %xmm5, %xmm5         # q_scalar += ...
    add $8, %r12
    dec %rdx
    jnz .Lcol_scalar

.Lcol_done:
    # Horizontal sum of ymm4 + xmm5 -> q_i
    vextractf128 $1, %ymm4, %xmm6
    vaddpd %xmm6, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4
    vaddsd %xmm5, %xmm4, %xmm4
    vmovsd %xmm4, (%r8)                # store q_i

    # Advance to next row
    add %r11, %rax          # row_ptr += stride
    add $8, %r10            # r_ptr += 8
    add $8, %r8             # q_ptr += 8
    dec %rsi
    jnz .Lrow_loop

.Lend:
    pop %r12
    pop %rbx
    ret

.size bicg, .-bicg
