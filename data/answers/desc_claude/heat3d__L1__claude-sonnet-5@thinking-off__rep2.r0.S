# void heat3d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Computes, for tsteps iterations:
#   B[i][j][k] = A[i][j][k] + 0.125*(A[i+1][j][k]-2A[i][j][k]+A[i-1][j][k])
#                           + 0.125*(A[i][j+1][k]-2A[i][j][k]+A[i][j-1][k])
#                           + 0.125*(A[i][j][k+1]-2A[i][j][k]+A[i][j][k-1])
#   then same with A,B swapped
# for interior points 1 <= i,j,k <= n-2.

    .text
    .globl heat3d
    .type heat3d, @function
heat3d:
    # Save callee-saved registers we use
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rdi
    push %rsi
    push %rdx
    push %rcx
    sub $8, %rsp      # keep stack 16-byte aligned (9 pushes so far + this = even count variance)

    # Arguments:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B

    movq %rdi, %r8     # r8 = tsteps (loop counter, step pairs)
    movq %rsi, %r9     # r9 = n
    movq %rdx, %r10    # r10 = A pointer (base, will be swapped each half-step)
    movq %rcx, %r11    # r11 = B pointer (base, will be swapped each half-step)

    cmp $1, %r8
    jl .Ldone

.Lstep_loop:
    # First half-step: compute B from A
    movq %r10, %rdi    # src = A
    movq %r11, %rsi    # dst = B
    movq %r9, %rdx     # n
    call heat3d_sweep

    # Second half-step: compute A from B
    movq %r11, %rdi    # src = B
    movq %r10, %rsi    # dst = A
    movq %r9, %rdx     # n
    call heat3d_sweep

    dec %r8
    jnz .Lstep_loop

.Ldone:
    add $8, %rsp
    pop %rcx
    pop %rdx
    pop %rsi
    pop %rdi
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
    .size heat3d, .-heat3d

# ---------------------------------------------------------------
# void heat3d_sweep(double *src, double *dst, long n)
# Writes dst[i][j][k] for interior points from src.
# rdi = src, rsi = dst, rdx = n
# This is a local helper (not exported), uses its own register set.
# ---------------------------------------------------------------
    .type heat3d_sweep, @function
heat3d_sweep:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rdi
    push %rsi
    push %rdx
    sub $8, %rsp

    movq %rdi, %r12     # r12 = src
    movq %rsi, %r13     # r13 = dst
    movq %rdx, %r14     # r14 = n

    # n2 = n*n  (plane size, in elements)
    movq %r14, %r15
    imulq %r14, %r15    # r15 = n*n

    movq $1, %rbx        # rbx = i, loop 1 .. n-2
    movq %r14, %rax
    sub $2, %rax         # rax = n-2 (last valid i)
    cmp %rbx, %rax
    jl .Lsweep_done       # if n-2 < 1, nothing to do

.Li_loop:
    movq $1, %rcx         # rcx = j, loop 1 .. n-2
.Lj_loop:
    # base index for (i, j, 0) = (i*n + j)*n
    movq %rbx, %rax
    imulq %r14, %rax      # i*n
    addq %rcx, %rax       # i*n + j
    imulq %r14, %rax      # (i*n+j)*n  -> base offset for k=0 at this i,j

    # pointers:
    # center_base = src + base*8
    # plane offset = n2*8 (for i+1/i-1)
    # row offset = n*8 (for j+1/j-1)
    movq %r12, %r8
    leaq (%r8, %rax, 8), %r8      # r8 = &src[i][j][0]

    movq %r15, %r9
    imulq $8, %r9                 # r9 = n2*8 bytes (i-plane stride)

    movq %r14, %r10
    imulq $8, %r10                 # r10 = n*8 bytes (j-row stride)

    # dst pointer at same offset
    movq %r13, %rdi
    leaq (%rdi, %rax, 8), %rdi    # rdi = &dst[i][j][0]

    movq $1, %r11          # k = 1, loop while k <= n-2
    movq %r14, %rsi
    sub $2, %rsi            # rsi = n-2

    cmp %r11, %rsi
    jl .Lk_done

    vbroadcastsd .Lc0125(%rip), %ymm15   # 0.125 constant broadcast
    vbroadcastsd .Lc2(%rip), %ymm14      # 2.0 constant broadcast

.Lk_loop_vec:
    # process 4 doubles at a time if possible
    movq %rsi, %rax         # rax = last valid k index (n-2)
    sub %r11, %rax
    add $1, %rax            # rax = remaining count (inclusive)
    cmp $4, %rax
    jl .Lk_loop_scalar

    # center = src[i][j][k..k+3]
    vmovupd (%r8, %r11, 8), %ymm0
    # i+1, i-1
    vmovupd (%r8, %r9, 1,) (%r11, 8)
    # fallback: compute addresses manually below instead of weird addressing
    jmp .Lk_vec_manual

.Lk_vec_manual:
    leaq (%r8, %r11, 8), %rax      # addr of center[k]
    movq %rax, %rbp                 # save center addr in rbp (we'll restore later via stack if needed)

    vmovupd (%rax), %ymm0            # center

    leaq (%rax, %r9, 1), %rdx        # center + n2*8  => i+1
    vmovupd (%rdx), %ymm1
    leaq (%rax), %rdx
    subq %r9, %rdx                   # center - n2*8 => i-1
    vmovupd (%rdx), %ymm2

    leaq (%rax, %r10, 1), %rdx       # center + n*8 => j+1
    vmovupd (%rdx), %ymm3
    leaq (%rax), %rdx
    subq %r10, %rdx                  # center - n*8 => j-1
    vmovupd (%rdx), %ymm4

    vmovupd 8(%rax), %ymm5           # k+1 (offset +8 bytes)
    vmovupd -8(%rax), %ymm6          # k-1

    # sum_i = ymm1 + ymm2 - 2*ymm0
    vmulpd %ymm14, %ymm0, %ymm7      # 2*center
    vaddpd %ymm1, %ymm2, %ymm8
    vsubpd %ymm7, %ymm8, %ymm8        # (i+1 + i-1 - 2*center)

    vaddpd %ymm3, %ymm4, %ymm9
    vsubpd %ymm7, %ymm9, %ymm9        # (j+1 + j-1 - 2*center)

    vaddpd %ymm5, %ymm6, %ymm10
    vsubpd %ymm7, %ymm10, %ymm10      # (k+1 + k-1 - 2*center)

    vaddpd %ymm9, %ymm8, %ymm8
    vaddpd %ymm10, %ymm8, %ymm8        # sum of three diffs
    vmulpd %ymm15, %ymm8, %ymm8        # * 0.125

    vaddpd %ymm0, %ymm8, %ymm0         # + center

    leaq (%rdi, %r11, 8), %rdx
    vmovupd %ymm0, (%rdx)

    addq $4, %r11
    jmp .Lk_loop_vec

.Lk_loop_scalar:
    cmp %rsi, %r11
    jg .Lk_done

    leaq (%r8, %r11, 8), %rax       # center addr

    vmovsd (%rax), %xmm0             # center

    leaq (%rax, %r9, 1), %rdx
    vmovsd (%rdx), %xmm1             # i+1
    leaq (%rax), %rdx
    subq %r9, %rdx
    vmovsd (%rdx), %xmm2             # i-1

    leaq (%rax, %r10, 1), %rdx
    vmovsd (%rdx), %xmm3             # j+1
    leaq (%rax), %rdx
    subq %r10, %rdx
    vmovsd (%rdx), %xmm4             # j-1

    vmovsd 8(%rax), %xmm5            # k+1
    vmovsd -8(%rax), %xmm6           # k-1

    vmovsd .Lc2(%rip), %xmm7
    vmulsd %xmm7, %xmm0, %xmm7        # 2*center

    vaddsd %xmm1, %xmm2, %xmm8
    vsubsd %xmm7, %xmm8, %xmm8

    vaddsd %xmm3, %xmm4, %xmm9
    vsubsd %xmm7, %xmm9, %xmm9

    vaddsd %xmm5, %xmm6, %xmm10
    vsubsd %xmm7, %xmm10, %xmm10

    vaddsd %xmm9, %xmm8, %xmm8
    vaddsd %xmm10, %xmm8, %xmm8

    vmovsd .Lc0125(%rip), %xmm11
    vmulsd %xmm11, %xmm8, %xmm8

    vaddsd %xmm0, %xmm8, %xmm0

    leaq (%rdi, %r11, 8), %rdx
    vmovsd %xmm0, (%rdx)

    incq %r11
    jmp .Lk_loop_scalar

.Lk_done:
    incq %rcx
    movq %r14, %rax
    sub $2, %rax
    cmp %rcx, %rax
    jge .Lj_loop

    incq %rbx
    movq %r14, %rax
    sub $2, %rax
    cmp %rbx, %rax
    jge .Li_loop

.Lsweep_done:
    add $8, %rsp
    pop %rdx
    pop %rsi
    pop %rdi
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
    .size heat3d_sweep, .-heat3d_sweep

    .section .rodata
    .align 8
.Lc0125:
    .double 0.125
.Lc2:
    .double 2.0
