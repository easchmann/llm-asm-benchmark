# void jacobi2d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

.text
.globl jacobi2d
.type jacobi2d,@function
jacobi2d:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # if tsteps < 1 or n < 3, nothing to do
    cmp $1, %rdi
    jl .Ldone
    cmp $3, %rsi
    jl .Ldone

    mov %rdi, %r15          # r15 = tsteps
    mov %rsi, %r14          # r14 = n
    mov %rdx, %r12          # r12 = A
    mov %rcx, %r13          # r13 = B

    xor %rbx, %rbx          # rbx = step counter
.Lstep_loop:
    cmp %r15, %rbx
    jge .Ldone

    # sweep1: B = f(A)
    mov %r12, %rdi
    mov %r13, %rsi
    mov %r14, %rdx
    call jacobi_sweep

    # sweep2: A = f(B)
    mov %r13, %rdi
    mov %r12, %rsi
    mov %r14, %rdx
    call jacobi_sweep

    inc %rbx
    jmp .Lstep_loop

.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
    .size jacobi2d, .-jacobi2d

# void jacobi_sweep(double *src, double *dst, long n)
# For i in [1, n-2], j in [1, n-2]:
#   dst[i*n+j] = 0.2 * (src[i*n+j] + src[i*n+j-1] + src[i*n+j+1]
#                        + src[(i-1)*n+j] + src[(i+1)*n+j])
# rdi = src, rsi = dst, rdx = n
.type jacobi_sweep,@function
jacobi_sweep:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r8            # r8 = src
    mov %rsi, %r9            # r9 = dst
    mov %rdx, %r10           # r10 = n

    mov %r10, %r11
    sub $2, %r11              # r11 = n-2 (number of interior rows/cols), could be >=1 since n>=3
    cmp $1, %r11
    jl .Lsweep_ret

    mov $0.2, %eax            # dummy, not used directly; load const via memory below
    movsd const_02(%rip), %xmm15   # xmm15 = 0.2 broadcast scalar
    vbroadcastsd const_02(%rip), %ymm14  # ymm14 = [0.2,0.2,0.2,0.2]

    mov $1, %r12               # i = 1
.Lrow_loop:
    cmp %r11, %r12
    jg .Lsweep_ret             # while i <= n-2  (i > n-2 -> done); note r11=n-2
    # actually need i <= n-2, loop while r12 <= n-2
    # compute row base pointers
    mov %r12, %rax
    imul %r10, %rax            # rax = i*n
    lea (%r8, %rax, 8), %rbx   # rbx = &src[i*n]      (current row)
    lea (%r9, %rax, 8), %r15   # r15 = &dst[i*n]      (current row)

    mov %rax, %rcx
    sub %r10, %rcx              # rcx = (i-1)*n
    lea (%r8, %rcx, 8), %r13    # r13 = &src[(i-1)*n]  (up row)

    mov %rax, %rcx
    add %r10, %rcx               # rcx = (i+1)*n
    lea (%r8, %rcx, 8), %r14     # r14 = &src[(i+1)*n]  (down row)

    mov $1, %rcx                 # j = 1
.Lcol_loop:
    # remaining columns = n-2 - j + 1 = n-1-j
    mov %r10, %rax
    dec %rax
    sub %rcx, %rax               # rax = n-1-j = remaining count
    cmp $4, %rax
    jl .Lcol_scalar

    # process 4 doubles at once: j..j+3
    vmovupd (%rbx, %rcx, 8), %ymm0        # center
    vmovupd -8(%rbx, %rcx, 8), %ymm1      # left  (j-1)
    vmovupd 8(%rbx, %rcx, 8), %ymm2       # right (j+1)
    vmovupd (%r13, %rcx, 8), %ymm3        # up
    vmovupd (%r14, %rcx, 8), %ymm4        # down

    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vaddpd %ymm4, %ymm0, %ymm0
    vmulpd %ymm14, %ymm0, %ymm0

    vmovupd %ymm0, (%r15, %rcx, 8)

    add $4, %rcx
    jmp .Lcol_loop

.Lcol_scalar:
    # scalar tail loop while j <= n-2
    mov %r10, %rax
    sub $2, %rax                 # rax = n-2
.Lcol_scalar_loop:
    cmp %rax, %rcx
    jg .Lcol_done

    movsd (%rbx, %rcx, 8), %xmm0       # center
    movsd -8(%rbx, %rcx, 8), %xmm1     # left
    addsd %xmm1, %xmm0
    movsd 8(%rbx, %rcx, 8), %xmm1      # right
    addsd %xmm1, %xmm0
    movsd (%r13, %rcx, 8), %xmm1       # up
    addsd %xmm1, %xmm0
    movsd (%r14, %rcx, 8), %xmm1       # down
    addsd %xmm1, %xmm0
    mulsd %xmm15, %xmm0
    movsd %xmm0, (%r15, %rcx, 8)

    inc %rcx
    jmp .Lcol_scalar_loop

.Lcol_done:
    inc %r12
    jmp .Lrow_loop

.Lsweep_ret:
    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
    .size jacobi_sweep, .-jacobi_sweep

.section .rodata
.align 8
const_02:
    .double 0.2
