# x86-64 SysV AT&T-syntax implementation of heat3d
#
# void heat3d(long tsteps, long n, double *A, double *B)
#
# Arguments: rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Memory layout: AT(X,i,j,k) = X[((i)*n+(j))*n+(k)]
#
# Register plan (persistent for whole function):
#   r10 = src pointer (A or B, alternates)
#   r11 = dst pointer (B or A, alternates)
#   r14 = n-2          (loop trip count for i,j,k)
#   r15 = stride_i = n*n*8   (bytes between (i,.,.) and (i+1,.,.))
#   rbx = stride_j = n*8     (bytes between (.,j,.) and (.,j+1,.))
#   r9  = offset_base = (n+1)*8  (byte offset of element (1,1,1) relative
#                                 to element (0,0,0), minus the i-stride
#                                 which is added separately)
#   rdi = tsteps counter
#
# Per-sweep temporaries (see SWEEP macro):
#   r12 = dst - src (constant offset added to a src-space pointer to get
#                    the corresponding dst-space pointer)
#   rax/rcx = p_i / icnt
#   r8 /rdx = p_j / jcnt
#   rsi/rbp = p_k / kcnt
#   r13     = scratch for neighbor address computation
#   xmm5 = 0.125, xmm6 = 0.25 (constants, loaded once)
#
# Simplification used: since
#   0.125*(ip1-2c+im1) + 0.125*(jp1-2c+jm1) + 0.125*(kp1-2c+km1) + c
#     = 0.125*(sum of 6 neighbors) + 0.25*c
# we compute it that way.

.macro SWEEP
    mov %r11, %r12
    sub %r10, %r12              # r12 = dst - src

    mov %r10, %rax
    add %r15, %rax
    add %r9, %rax                # rax = p_i = src + stride_i + offset_base

    mov %r14, %rcx                # icnt = n-2
1:
    mov %rax, %r8                  # p_j = p_i
    mov %r14, %rdx                 # jcnt = n-2
2:
    mov %r8, %rsi                   # p_k = p_j
    mov %r14, %rbp                  # kcnt = n-2
3:
    movsd (%rsi), %xmm0              # center

    mov %rsi, %r13
    sub %r15, %r13
    movsd (%r13), %xmm1              # i-1
    mov %rsi, %r13
    add %r15, %r13
    movsd (%r13), %xmm2              # i+1
    addsd %xmm2, %xmm1

    mov %rsi, %r13
    sub %rbx, %r13
    movsd (%r13), %xmm2              # j-1
    addsd %xmm2, %xmm1
    mov %rsi, %r13
    add %rbx, %r13
    movsd (%r13), %xmm2              # j+1
    addsd %xmm2, %xmm1

    movsd -8(%rsi), %xmm2             # k-1
    addsd %xmm2, %xmm1
    movsd 8(%rsi), %xmm2              # k+1
    addsd %xmm2, %xmm1                # xmm1 = sum of 6 neighbors

    mulsd %xmm5, %xmm1                # *0.125
    mulsd %xmm6, %xmm0                 # center*0.25
    addsd %xmm1, %xmm0                 # final value

    movsd %xmm0, (%rsi,%r12,1)          # store into dst array

    add $8, %rsi
    dec %rbp
    jnz 3b

    add %rbx, %r8
    dec %rdx
    jnz 2b

    add %r15, %rax
    dec %rcx
    jnz 1b
.endm

.section .rodata
    .align 8
.Lconst0125:
    .double 0.125
.Lconst025:
    .double 0.25

.text
.globl heat3d
heat3d:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    movsd .Lconst0125(%rip), %xmm5
    movsd .Lconst025(%rip), %xmm6

    mov %rdx, %r10               # src = A
    mov %rcx, %r11               # dst = B

    lea -2(%rsi), %r14            # n-2

    mov %rsi, %rax
    imul %rsi, %rax                # n*n
    lea (,%rax,8), %r15             # stride_i = n*n*8

    lea (,%rsi,8), %rbx              # stride_j = n*8

    lea 1(%rsi), %r9
    shl $3, %r9                      # offset_base = (n+1)*8

    test %rdi, %rdi
    jz .Lskip

.Lt_loop:
    SWEEP
    xchg %r10, %r11
    SWEEP
    xchg %r10, %r11
    dec %rdi
    jnz .Lt_loop

.Lskip:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
