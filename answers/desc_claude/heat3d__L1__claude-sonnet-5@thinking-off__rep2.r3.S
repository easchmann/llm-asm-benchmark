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
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp      # keep stack 16-byte aligned (6 pushes + 8 = 56, +8 ret = 64)

    movq %rdi, %r8     # r8 = tsteps (loop counter)
    movq %rsi, %r9     # r9 = n
    movq %rdx, %r10    # r10 = A pointer
    movq %rcx, %r11    # r11 = B pointer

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
# ---------------------------------------------------------------
    .type heat3d_sweep, @function
heat3d_sweep:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    # 6 pushes = 48 bytes, +8 return addr = 56 bytes on stack at entry to body.
    # Need total multiple of 16 for calls, but we don't call anything here,
    # so no further alignment requirement. Just keep registers straight.

    movq %rdi, %r12     # r12 = src
    movq %rsi, %r13     # r13 = dst
    movq %rdx, %r14     # r14 = n

    # last valid index = n-2 ; if n-2 < 1 (i.e. n < 3) nothing to do
    movq %r14, %r15
    sub $2, %r15         # r15 = n-2  (last valid index, inclusive)
    cmp $1, %r15
    jl .Lsweep_done

    # n2 = n*n  (plane size, in elements) -> store in rbx
    movq %r14, %rbx
    imulq %r14, %rbx     # rbx = n*n (element stride for i+-1)

    movq $1, %r8          # r8 = i, loop 1 .. n-2

.Li_loop:
    movq $1, %r9          # r9 = j, loop 1 .. n-2

.Lj_loop:
    # base index for (i, j, 0) = (i*n + j)*n
    movq %r8, %rax
    imulq %r14, %rax      # i*n
    addq %r9, %rax        # i*n + j
    imulq %r14, %rax      # (i*n+j)*n  -> base offset (elements) for k=0 at this i,j

    # src/dst pointers at (i,j,0), in bytes
    leaq (%r12, %rax, 8), %r10     # r10 = &src[i][j][0]
    leaq (%r13, %rax, 8), %r11     # r11 = &dst[i][j][0]

    movq $1, %rcx          # rcx = k, loop 1 .. n-2

.Lk_loop:
    cmp %r15, %rcx
    jg .Lk_done

    leaq (%r10, %rcx, 8), %rax      # rax = addr of center[k] in src

    movsd (%rax), %xmm0             # center

    # i+1, i-1 : offset by n2 elements = n2*8 bytes
    movq %rbx, %rdx
    shlq $3, %rdx                   # rdx = n2*8 (bytes)
    movsd (%rax, %rdx), %xmm1       # center + n2*8 => i+1
    movsd -0(%rax), %xmm2           # placeholder, overwritten below
    movq %rax, %rsi
    subq %rdx, %rsi
    movsd (%rsi), %xmm2             # center - n2*8 => i-1

    # j+1, j-1 : offset by n elements = n*8 bytes
    movq %r14, %rdx
    shlq $3, %rdx                   # rdx = n*8 (bytes)
    movsd (%rax, %rdx), %xmm3       # center + n*8 => j+1
    movq %rax, %rsi
    subq %rdx, %rsi
    movsd (%rsi), %xmm4             # center - n*8 => j-1

    movsd 8(%rax), %xmm5            # k+1
    movsd -8(%rax), %xmm6           # k-1

    movsd .Lc2(%rip), %xmm7
    mulsd %xmm0, %xmm7               # 2*center

    addsd %xmm2, %xmm1               # i+1 + i-1
    subsd %xmm7, %xmm1               # (i+1 + i-1 - 2*center)

    addsd %xmm4, %xmm3               # j+1 + j-1
    subsd %xmm7, %xmm3               # (j+1 + j-1 - 2*center)

    addsd %xmm6, %xmm5               # k+1 + k-1
    subsd %xmm7, %xmm5               # (k+1 + k-1 - 2*center)

    addsd %xmm3, %xmm1
    addsd %xmm5, %xmm1               # sum of three diffs

    movsd .Lc0125(%rip), %xmm8
    mulsd %xmm8, %xmm1               # * 0.125

    addsd %xmm1, %xmm0               # + center

    leaq (%r11, %rcx, 8), %rdx
    movsd %xmm0, (%rdx)

    incq %rcx
    jmp .Lk_loop

.Lk_done:
    incq %r9
    cmp %r15, %r9
    jle .Lj_loop

    incq %r8
    cmp %r15, %r8
    jle .Li_loop

.Lsweep_done:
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
