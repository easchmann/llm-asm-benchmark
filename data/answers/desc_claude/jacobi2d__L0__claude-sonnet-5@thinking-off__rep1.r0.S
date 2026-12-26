# void jacobi2d(long tsteps, long n, double *A, double *B)
# AT&T syntax, x86-64 SysV ABI

.globl jacobi2d
.type jacobi2d,@function

jacobi2d:
    # args: rdi=tsteps, rsi=n, rdx=A, rcx=B
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp

    cmp $1, %rdi
    jl .Ldone

    # n-2 must be >= 1 for any interior work; n >= 3 guaranteed
    mov %rsi, %r15          # n
    mov %rdx, %r13          # A
    mov %rcx, %r14          # B
    mov %rdi, %rbp          # tsteps

.Ltloop:
    # sweep1: B from A
    mov %r13, %rdi           # src = A
    mov %r14, %rsi           # dst = B
    call jacobi2d_sweep

    # sweep2: A from B
    mov %r14, %rdi           # src = B
    mov %r13, %rsi           # dst = A
    call jacobi2d_sweep

    dec %rbp
    jnz .Ltloop

.Ldone:
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# void jacobi2d_sweep(double *src /*rdi*/, double *dst /*rsi*/)
# uses n in %r15, computes dst[i*n+j] = 0.2*(src[i*n+j]+src[i*n+j-1]+src[i*n+j+1]+src[(i+1)*n+j]+src[(i-1)*n+j])
# for 1<=i<n-1, 1<=j<n-1
jacobi2d_sweep:
    push %rbx
    push %r8
    push %r9
    push %r10
    push %r11
    push %r12

    mov %r15, %r8            # n
    sub $2, %r8              # n-2 = number of interior rows/cols
    cmp $1, %r8
    jl .Lsweep_ret           # nothing to do if n-2 < 1

    # row loop: i from 1 to n-2
    mov $1, %r9               # i

    vmovsd .Lpoint2(%rip), %xmm8   # broadcast constant into xmm8 (scalar; we'll use vbroadcastsd for vector)
    vbroadcastsd .Lpoint2(%rip), %ymm9

.Lrow_loop:
    cmp %r8, %r9
    jg .Lsweep_ret            # i > n-2 -> done (r8 holds n-2, loop while i<=n-2)

    # compute row base offset: i*n
    mov %r9, %rax
    imul %r15, %rax           # rax = i*n
    lea (%rdi,%rax,8), %r10   # r10 = src + i*n  (pointer to src[i*n])
    lea (%rsi,%rax,8), %r11   # r11 = dst + i*n  (pointer to dst[i*n])

    # pointer to src[(i-1)*n] and src[(i+1)*n]
    mov %r10, %r12
    sub %r15, %rax            # not used; recompute via offset arithmetic instead
    # Instead compute directly using n in bytes
    mov %r15, %rbx
    shl $3, %rbx               # rbx = n*8 bytes

    lea -8(%rbx), %rax         # unused placeholder to keep flags; will overwrite
    # up = src + (i-1)*n = r10 - n
    mov %r10, %rax
    sub %rbx, %rax             # rax = up pointer
    # down = src + (i+1)*n = r10 + n
    mov %r10, %rcx
    add %rbx, %rcx             # rcx = down pointer

    # j loop: process columns 1..n-2, vectorized by 4 doubles (AVX), remainder scalar
    mov $1, %r12               # j = 1
    mov %r8, %rbx               # last valid j index = n-2 (r8 = n-2)

.Lcol_vec_loop:
    # need j+3 <= n-2  i.e. j <= n-2-3
    mov %rbx, %rdx
    sub $3, %rdx
    cmp %rdx, %r12
    jg .Lcol_scalar_loop

    # load center: src row at offset j
    vmovupd (%r10,%r12,8), %ymm0        # center
    vmovupd -8(%r10,%r12,8), %ymm1      # left  (j-1)
    vmovupd 8(%r10,%r12,8), %ymm2       # right (j+1)
    vmovupd (%rax,%r12,8), %ymm3        # up
    vmovupd (%rcx,%r12,8), %ymm4        # down

    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vaddpd %ymm4, %ymm0, %ymm0
    vmulpd %ymm9, %ymm0, %ymm0

    vmovupd %ymm0, (%r11,%r12,8)

    add $4, %r12
    jmp .Lcol_vec_loop

.Lcol_scalar_loop:
    cmp %rbx, %r12
    jg .Lrow_next

    vmovsd (%r10,%r12,8), %xmm0         # center
    vmovsd -8(%r10,%r12,8), %xmm1       # left
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd 8(%r10,%r12,8), %xmm1        # right
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd (%rax,%r12,8), %xmm1         # up
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd (%rcx,%r12,8), %xmm1         # down
    vaddsd %xmm1, %xmm0, %xmm0
    vmulsd .Lpoint2(%rip), %xmm0, %xmm0

    vmovsd %xmm0, (%r11,%r12,8)

    inc %r12
    jmp .Lcol_scalar_loop

.Lrow_next:
    inc %r9
    jmp .Lrow_loop

.Lsweep_ret:
    pop %r12
    pop %r11
    pop %r10
    pop %r9
    pop %r8
    pop %rbx
    ret

.section .rodata
.align 8
.Lpoint2:
    .double 0.2
