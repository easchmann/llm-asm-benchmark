.section .text
.globl atax
.type atax, @function
atax:
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Move arguments to working registers
    mov %rdi, %r12       # m
    mov %rsi, %r13       # n
    mov %rdx, %r14       # A
    mov %rcx, %r15       # x
    mov %r8, %rbx        # y
    mov %r9, %rdx        # tmp (use rdx as tmp_ptr)

    # Zero y (length n)
    vxorpd %ymm0, %ymm0, %ymm0
    mov %r13, %r8        # n
    shr $2, %r8          # vector count (n/4)
    xor %rax, %rax       # element index
    test %r8, %r8
    jz .Lzero_scalar
.Lzero_vec:
    vmovupd %ymm0, (%rbx, %rax, 8)
    add $4, %rax
    dec %r8
    jnz .Lzero_vec

.Lzero_scalar:
    mov %r13, %r8
    and $3, %r8
    test %r8, %r8
    jz .Lrow_loop_init
.Lzero_scalar_loop:
    vmovq %xmm0, (%rbx, %rax, 8)
    inc %rax
    dec %r8
    jnz .Lzero_scalar_loop

.Lrow_loop_init:
    # Prepare for row loop
    mov %r14, %r10       # row_ptr = A
    mov %r13, %r11       # row_stride = n * 8
    shl $3, %r11
    # tmp_ptr already in %rdx

    test %r12, %r12
    jz .Lend_row_loop

.Lrow_loop:
    # Compute dot = row_ptr^T * x
    vxorpd %ymm2, %ymm2, %ymm2   # accumulator for 4 lanes
    xor %rax, %rax               # byte offset
    mov %r13, %r8
    shr $2, %r8                  # vector count (n/4)
    test %r8, %r8
    jz .Ldot_remainder
.Ldot_vec_loop:
    vmovupd (%r10, %rax), %ymm4      # load 4 doubles from row
    vmovupd (%r15, %rax), %ymm5      # load 4 doubles from x
    vfmadd231pd %ymm4, %ymm5, %ymm2  # ymm2 += ymm4 * ymm5
    add $32, %rax                    # advance by 4 doubles (32 bytes)
    dec %r8
    jnz .Ldot_vec_loop

.Ldot_remainder:
    # Horizontal sum of ymm2 to scalar in xmm2
    vextractf128 $1, %ymm2, %xmm3
    vaddpd %xmm3, %xmm2, %xmm2       # xmm2 = [lane0+lane2, lane1+lane3]
    vhaddpd %xmm2, %xmm2, %xmm2      # xmm2[0] = sum of all 4 lanes

    # Scalar remainder (n % 4)
    mov %r13, %r8
    and $3, %r8
    test %r8, %r8
    jz .Ldot_done
    vxorpd %xmm4, %xmm4, %xmm4
.Ldot_scalar_loop:
    vmovsd (%r10, %rax), %xmm5
    vmovsd (%r15, %rax), %xmm6
    vmulsd %xmm5, %xmm6, %xmm5
    vaddsd %xmm5, %xmm4, %xmm4
    add $8, %rax
    dec %r8
    jnz .Ldot_scalar_loop
    vaddsd %xmm4, %xmm2, %xmm2

.Ldot_done:
    # Store dot to tmp
    vmovsd %xmm2, (%rdx)
    add $8, %rdx

    # Broadcast dot to ymm1 for vector update
    vbroadcastsd %xmm2, %ymm1

    # Update y += dot * row
    xor %rax, %rax
    mov %r13, %r8
    shr $2, %r8
    test %r8, %r8
    jz .Lupdate_remainder
.Lupdate_vec_loop:
    vmovupd (%rbx, %rax), %ymm4
    vmovupd (%r10, %rax), %ymm5
    vfmadd231pd %ymm1, %ymm5, %ymm4
    vmovupd %ymm4, (%rbx, %rax)
    add $32, %rax
    dec %r8
    jnz .Lupdate_vec_loop

.Lupdate_remainder:
    mov %r13, %r8
    and $3, %r8
    test %r8, %r8
    jz .Lrow_done
.Lupdate_scalar_loop:
    vmovsd (%rbx, %rax), %xmm4
    vmovsd (%r10, %rax), %xmm5
    vfmadd231sd %xmm1, %xmm5, %xmm4
    vmovsd %xmm4, (%rbx, %rax)
    add $8, %rax
    dec %r8
    jnz .Lupdate_scalar_loop

.Lrow_done:
    add %r11, %r10       # row_ptr += row_stride
    dec %r12
    jnz .Lrow_loop

.Lend_row_loop:
    # Restore callee-saved registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
