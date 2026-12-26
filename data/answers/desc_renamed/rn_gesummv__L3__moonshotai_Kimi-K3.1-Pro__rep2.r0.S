    .text
    .globl combo_matvec
    .type combo_matvec, @function

# Arguments (System V AMD64):
#   rdi   = out
#   rsi   = Q
#   xmm0  = b2
#   rdx   = n
#   rcx   = work (unused)
#   r8    = P
#   xmm1  = a1
#   r9    = xv
#
# out is initialized from column zero, then updated one matrix column at
# a time.  This computes
#     out = a1 * (P * xv) + b2 * (Q * xv)
# without requiring an intermediate vector.

combo_matvec:
    movq    %rdx, %rcx              # keep n in rcx

    movq    %rcx, %r11
    shlq    $3, %r11                # r11 = n * 8 = column stride/vector bytes

    movq    %rcx, %r10
    andq    $-4, %r10
    shlq    $3, %r10                # r10 = 32 * floor(n / 4)

    # Coefficients for column zero.
    vmovsd  (%r9), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm3     # a1 * xv[0]
    vmulsd  %xmm0, %xmm2, %xmm4     # b2 * xv[0]
    vbroadcastsd %xmm3, %ymm3
    vbroadcastsd %xmm4, %ymm4

    xorl    %eax, %eax              # row byte offset

.Lfirst_vector_loop:
    cmpq    %r10, %rax
    jae     .Lfirst_scalar_loop

    vmovupd (%r8,%rax), %ymm5
    vmulpd  %ymm3, %ymm5, %ymm5
    vmovupd (%rsi,%rax), %ymm6
    vmulpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm5, %ymm5
    vmovupd %ymm5, (%rdi,%rax)

    addq    $32, %rax
    jmp     .Lfirst_vector_loop

.Lfirst_scalar_loop:
    cmpq    %r11, %rax
    jae     .Lfirst_column_done

    vmovsd  (%r8,%rax), %xmm5
    vmulsd  %xmm3, %xmm5, %xmm5
    vmovsd  (%rsi,%rax), %xmm6
    vmulsd  %xmm4, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmovsd  %xmm5, (%rdi,%rax)

    addq    $8, %rax
    jmp     .Lfirst_scalar_loop

.Lfirst_column_done:
    addq    %r11, %r8               # advance P and Q to column one
    addq    %r11, %rsi

    movl    $1, %edx                # column index j
    cmpq    %rcx, %rdx
    jge     .Ldone

.Lcolumn_loop:
    vmovsd  (%r9,%rdx,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm3     # a1 * xv[j]
    vmulsd  %xmm0, %xmm2, %xmm4     # b2 * xv[j]
    vbroadcastsd %xmm3, %ymm3
    vbroadcastsd %xmm4, %ymm4

    xorl    %eax, %eax

.Lupdate_vector_loop:
    cmpq    %r10, %rax
    jae     .Lupdate_scalar_loop

    vmovupd (%r8,%rax), %ymm5
    vmulpd  %ymm3, %ymm5, %ymm5
    vmovupd (%rsi,%rax), %ymm6
    vmulpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm5, %ymm5
    vaddpd  (%rdi,%rax), %ymm5, %ymm5
    vmovupd %ymm5, (%rdi,%rax)

    addq    $32, %rax
    jmp     .Lupdate_vector_loop

.Lupdate_scalar_loop:
    cmpq    %r11, %rax
    jae     .Lcolumn_done

    vmovsd  (%r8,%rax), %xmm5
    vmulsd  %xmm3, %xmm5, %xmm5
    vmovsd  (%rsi,%rax), %xmm6
    vmulsd  %xmm4, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vaddsd  (%rdi,%rax), %xmm5, %xmm5
    vmovsd  %xmm5, (%rdi,%rax)

    addq    $8, %rax
    jmp     .Lupdate_scalar_loop

.Lcolumn_done:
    addq    %r11, %r8
    addq    %r11, %rsi
    incq    %rdx
    cmpq    %rcx, %rdx
    jl      .Lcolumn_loop

.Ldone:
    vzeroupper
    ret

    .size combo_matvec, .-combo_matvec
    .section .note.GNU-stack,"",@progbits
