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
    jz 1f
1:
    vmovupd %ymm0, (%rbx, %rax, 8)
    add $4, %rax
    dec %r8
    jnz 1b
    # remainder elements
    mov %r13, %r8
    and $3, %r8
    test %r8, %r8
    jz 2f
2:
    vmovq %xmm0, (%rbx, %rax, 8)
    inc %rax
    dec %r8
    jnz 2b

2:
    # Prepare for row loop
    mov %r14, %r10       # row_ptr = A
    mov %r13, %r11       # row_stride = n * 8
    shl $3, %r11
    # tmp_ptr already in %rdx

    test %r12, %r12
    jz end_row_loop

row_loop:
    # Compute dot = row_ptr^T * x
    vxorpd %ymm2, %ymm2, %ymm2   # accumulator for 4 lanes
    xor %rax, %rax               # byte offset
    mov %r13, %r8
    shr $2, %r8                  # vector count (n/4)
    test %r8, %r8
    jz dot_remainder
dot_loop:
    vmovupd (%r10, %rax), %ymm4      # load 4 doubles from row
    vmovupd (%r15, %rax), %ymm5      # load 4 doubles from x
    vfmadd231pd %ymm4, %ymm5, %ymm2  # ymm2 += ymm4 * ymm5
    add $32, %rax                    # advance by 4 doubles (32 bytes)
    dec %r8
    jnz dot_loop

dot_remainder:
    # Horizontal sum of ymm2 to scalar in xmm2
    vextractf128 $1, %ymm2, %xmm3
    vaddpd %xmm3, %xmm2, %xmm2       # xmm2 = [lane0+lane2, lane1+lane3]
    vhaddpd %xmm2, %xmm2, %xmm2      # xmm2[0] = sum of all 4 lanes

    # Scalar remainder (n % 4)
    mov %r13, %r8
    and $3, %r8
    test %r8, %r8
    jz dot_done
    vxorpd %xmm4, %xmm4, %xmm4
dot_scalar_loop:
    vmovsd (%r10, %rax), %xmm5
    vmovsd (%r15, %rax), %xmm6
    vmulsd %xmm5, %xmm6, %xmm5
    vaddsd %xmm5, %xmm4, %xmm4
    add $8, %rax
    dec %r8
    jnz dot_scalar_loop
    vaddsd %xmm4, %xmm2, %xmm2

dot_done:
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
    jz update_remainder
update_loop:
    vmovupd (%rbx, %rax), %ymm4
    vmovupd (%r10, %rax), %ymm5
    vfmadd231pd %ymm1, %ymm5, %ymm4
    vmovupd %ymm4, (%rbx, %rax)
    add $32, %rax
    dec %r8
    jnz update_loop

update_remainder:
    mov %r13, %r8
    and $3, %r8
    test %r8, %r8
    jz row_done
    vmovsd %xmm1, %xmm3   # scalar dot
update_scalar_loop:
    vmovsd (%rbx, %rax), %xmm4
    vmovsd (%r10, %rax), %xmm5
    vfmadd231sd %xmm3, %xmm5, %xmm4
    vmovsd %xmm4, (%rbx, %rax)
    add $8, %rax
    dec %r8
    jnz update_scalar_loop

row_done:
    add %r11, %r10       # row_ptr += row_stride
    dec %r12
    jnz row_loop

end_row_loop:
    # Restore callee-saved registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
