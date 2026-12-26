    .text
    .globl heat3d
    .type heat3d, @function

    .section .rodata
.LC0:
    .double 0.125

    .text

.macro stencil_update src, dest
    # src, dest are caller-saved registers (e.g., r14, r15)
    # r13 = n, rbp = n^2*8 (offset across i), r10 = n*8 (offset across j)
    # m = n-2 stored at [rsp+8]

    # Set source and destination pointers
    mov %\src, %rsi
    mov %\dest, %rdi

    # Loop over i (1 .. m)
    mov $1, %r8
.Lst_i_loop_\@:
    # i * offset_i
    mov %r8, %rax
    imul %rbp, %rax
    mov %rax, %rcx          # rcx = i*offset_i

    # Loop over j (1 .. m)
    mov $1, %r9
.Lst_j_loop_\@:
    # j * offset_j
    mov %r9, %rax
    imul %r10, %rax
    mov %rax, %rdx          # rdx = j*offset_j

    # Base addresses for current (i,j)
    lea (%rsi,%rcx), %r11   # r11 = src + i*offset_i
    add %rdx, %r11          # r11 = src + i*offset_i + j*offset_j
    lea (%rdi,%rcx), %r12   # r12 = dst + i*offset_i
    add %rdx, %r12          # r12 = dst + i*offset_i + j*offset_j

    # Load m
    mov 8(%rsp), %rax       # m

    # If m < 4, skip vector path
    cmp $4, %rax
    jl .Lst_no_vector_\@

    # ----- vector loop (4 k's at a time) -----
    mov %rax, %rcx
    sub $3, %rcx            # k_end_vec = m-3
    mov $1, %rdx            # k = 1
.Lst_vector_loop_\@:
    cmp %rcx, %rdx
    jg .Lst_vector_done_\@

    # Compute center address = r11 + k*8
    lea (%r11,%rdx,8), %rax

    vmovupd (%rax), %ymm0       # center
    vmovupd -8(%rax), %ymm1     # left
    vmovupd 8(%rax), %ymm2      # right

    mov %rax, %rsi
    sub %rbp, %rsi              # up
    vmovupd (%rsi), %ymm3

    lea (%rax,%rbp), %rsi       # down
    vmovupd (%rsi), %ymm4

    mov %rax, %rsi
    sub %r10, %rsi              # front
    vmovupd (%rsi), %ymm5

    lea (%rax,%r10), %rsi       # back
    vmovupd (%rsi), %ymm6

    # sum = 2*center + left+right+up+down+front+back
    vaddpd %ymm0, %ymm0, %ymm7
    vaddpd %ymm1, %ymm7, %ymm7
    vaddpd %ymm2, %ymm7, %ymm7
    vaddpd %ymm3, %ymm7, %ymm7
    vaddpd %ymm4, %ymm7, %ymm7
    vaddpd %ymm5, %ymm7, %ymm7
    vaddpd %ymm6, %ymm7, %ymm7

    vmulpd %ymm8, %ymm7, %ymm7  # *0.125

    # store to dest
    lea (%r12,%rdx,8), %rsi
    vmovupd %ymm7, (%rsi)

    add $4, %rdx
    jmp .Lst_vector_loop_\@

.Lst_vector_done_\@:
    # next k to process is in %rdx ; if it exceeds m, we are done
    mov 8(%rsp), %rax
    cmp %rax, %rdx
    jg .Lst_k_done_\@
    # else fall through to scalar tail

.Lst_no_vector_\@:
    mov $1, %rdx            # k = 1

.Lst_scalar_loop_\@:
    mov 8(%rsp), %rax       # m
    cmp %rax, %rdx
    jg .Lst_k_done_\@

    # scalar computation
    lea (%r11,%rdx,8), %rax     # center address
    vmovsd (%rax), %xmm0
    vmovsd -8(%rax), %xmm1
    vmovsd 8(%rax), %xmm2

    mov %rax, %rsi
    sub %rbp, %rsi
    vmovsd (%rsi), %xmm3

    lea (%rax,%rbp), %rsi
    vmovsd (%rsi), %xmm4

    mov %rax, %rsi
    sub %r10, %rsi
    vmovsd (%rsi), %xmm5

    lea (%rax,%r10), %rsi
    vmovsd (%rsi), %xmm6

    vaddsd %xmm0, %xmm0, %xmm7
    vaddsd %xmm1, %xmm7, %xmm7
    vaddsd %xmm2, %xmm7, %xmm7
    vaddsd %xmm3, %xmm7, %xmm7
    vaddsd %xmm4, %xmm7, %xmm7
    vaddsd %xmm5, %xmm7, %xmm7
    vaddsd %xmm6, %xmm7, %xmm7
    vmulsd %xmm8, %xmm7, %xmm7  # *0.125

    lea (%r12,%rdx,8), %rsi
    vmovsd %xmm7, (%rsi)

    inc %rdx
    jmp .Lst_scalar_loop_\@

.Lst_k_done_\@:
    inc %r9
    mov 8(%rsp), %rax
    cmp %rax, %r9
    jg .Lst_j_done_\@
    jmp .Lst_j_loop_\@
.Lst_j_done_\@:
    inc %r8
    mov 8(%rsp), %rax
    cmp %rax, %r8
    jg .Lst_i_done_\@
    jmp .Lst_i_loop_\@
.Lst_i_done_\@:
.endm

heat3d:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $24, %rsp

    # Save arguments
    mov %rdi, (%rsp)        # tsteps -> [rsp]
    mov %rsi, %r13          # n
    mov %rdx, %r14          # A
    mov %rcx, %r15          # B

    # m = n-2
    mov %r13, %rax
    sub $2, %rax
    mov %rax, 8(%rsp)       # m -> [rsp+8]

    # Compute offsets
    mov %r13, %rax
    imul %r13, %rax         # n^2
    shl $3, %rax            # n^2*8
    mov %rax, %rbp          # offset_i
    mov %r13, %r10
    shl $3, %r10            # n*8 = offset_j

    # Step counter
    mov (%rsp), %rbx        # tsteps

    # Preload 0.125 into ymm8/xmm8
    vbroadcastsd .LC0(%rip), %ymm8

.Lstep_loop:
    stencil_update r14, r15   # B <- f(A)
    stencil_update r15, r14   # A <- f(B)

    dec %rbx
    jnz .Lstep_loop

    add $24, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
    .size heat3d, .-heat3d
