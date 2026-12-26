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

    cmp $1, %rdi
    jl .Ldone
    cmp $3, %rsi
    jl .Ldone

    mov %rdi, %r15
    mov %rsi, %r14
    mov %rdx, %r12
    mov %rcx, %r13

    xor %rbx, %rbx
.Lstep_loop:
    cmp %r15, %rbx
    jge .Ldone

    mov %r12, %rdi
    mov %r13, %rsi
    mov %r14, %rdx
    call jacobi_sweep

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
# For i in 1..n-2, j in 1..n-2:
#   dst[i*n+j] = 0.2 * (src[i*n+j] + src[i*n+j-1] + src[i*n+j+1]
#                        + src[(i-1)*n+j] + src[(i+1)*n+j])
.type jacobi_sweep,@function
jacobi_sweep:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r8
    mov %rsi, %r9
    mov %rdx, %r10

    mov %r10, %r11
    sub $2, %r11
    cmp $1, %r11
    jl .Lsweep_ret

    movsd const_02(%rip), %xmm15
    vbroadcastsd const_02(%rip), %ymm14

    mov $1, %r12
.Lrow_loop:
    cmp %r11, %r12
    jg .Lsweep_ret

    mov %r12, %rax
    imul %r10, %rax
    lea (%r8, %rax, 8), %rbx
    lea (%r9, %rax, 8), %r15

    mov %rax, %rcx
    sub %r10, %rcx
    lea (%r8, %rcx, 8), %r13

    mov %rax, %rcx
    add %r10, %rcx
    lea (%r8, %rcx, 8), %r14

    mov $1, %rcx
.Lcol_loop:
    mov %r10, %rax
    dec %rax
    sub %rcx, %rax
    cmp $4, %rax
    jl .Lcol_scalar

    vmovupd (%rbx, %rcx, 8), %ymm0
    vmovupd -8(%rbx, %rcx, 8), %ymm1
    vmovupd 8(%rbx, %rcx, 8), %ymm2
    vmovupd (%r13, %rcx, 8), %ymm3
    vmovupd (%r14, %rcx, 8), %ymm4

    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vaddpd %ymm4, %ymm0, %ymm0
    vmulpd %ymm14, %ymm0, %ymm0

    vmovupd %ymm0, (%r15, %rcx, 8)

    add $4, %rcx
    jmp .Lcol_loop

.Lcol_scalar:
    mov %r10, %rax
    sub $2, %rax
.Lcol_scalar_loop:
    cmp %rax, %rcx
    jg .Lcol_done

    movsd (%rbx, %rcx, 8), %xmm0
    movsd -8(%rbx, %rcx, 8), %xmm1
    addsd %xmm1, %xmm0
    movsd 8(%rbx, %rcx, 8), %xmm1
    addsd %xmm1, %xmm0
    movsd (%r13, %rcx, 8), %xmm1
    addsd %xmm1, %xmm0
    movsd (%r14, %rcx, 8), %xmm1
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
