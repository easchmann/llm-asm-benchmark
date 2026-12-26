    .text
    .globl jacobi2d
    .type jacobi2d, @function

# void jacobi2d(long tsteps, long n, double *A, double *B)
#
# rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Each sweep reads the current source matrix and writes the destination matrix.
# The sweeps alternate A->B, B->A, so 2*tsteps sweeps leave the result in A.
# The sums are evaluated in the same order as the C code, with no FMA, so the
# results are bit-identical to the scalar reference.
#
# Register use:
#   rbp = sweeps remaining        r8  = row stride in bytes (n*8)
#   r9  = n-1 (loop bound)        r12 = source base
#   r13 = destination base        rbx = byte offset of current row
#   r14 = i                       rsi = source row pointer
#   rdi = destination row pointer r10 = source row i+1
#   r11 = source row i-1          rcx = j, rax = temp
#   ymm15 = broadcast 0.2

jacobi2d:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14

    cmp $1, %rdi
    jl .Ldone                       # tsteps < 1: nothing to do
    cmp $3, %rsi
    jl .Ldone                       # n < 3: no interior points

    vbroadcastsd .LC0(%rip), %ymm15 # 0.2
    lea (,%rsi,8), %r8              # stride in bytes
    lea -1(%rsi), %r9               # n-1
    lea (%rdi,%rdi), %rbp           # 2*tsteps sweeps
    mov %rdx, %r12                  # src = A
    mov %rcx, %r13                  # dst = B

.Lsweep:
    test %rbp, %rbp
    jz .Lfinish
    mov $1, %r14                    # i = 1
    mov %r8, %rbx                   # row offset for i = 1

.Lrow:
    lea (%r12,%rbx), %rsi           # src row i
    lea (%r13,%rbx), %rdi           # dst row i
    lea (%rsi,%r8), %r10            # src row i+1
    mov %rsi, %r11
    sub %r8, %r11                   # src row i-1
    mov $1, %rcx                    # j = 1

.Lvec:                              # process 4 doubles while j+4 <= n-1
    lea 4(%rcx), %rax
    cmp %r9, %rax
    ja .Ltail
    vmovupd (%rsi,%rcx,8), %ymm0            # c
    vaddpd -8(%rsi,%rcx,8), %ymm0, %ymm0    # + left
    vaddpd 8(%rsi,%rcx,8), %ymm0, %ymm0     # + right
    vaddpd (%r10,%rcx,8), %ymm0, %ymm0      # + down
    vaddpd (%r11,%rcx,8), %ymm0, %ymm0      # + up
    vmulpd %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%rcx,8)
    mov %rax, %rcx
    jmp .Lvec

.Ltail:                             # remaining j < n-1, one at a time
    cmp %r9, %rcx
    jae .Lrowend
    vmovsd (%rsi,%rcx,8), %xmm0
    vaddsd -8(%rsi,%rcx,8), %xmm0, %xmm0
    vaddsd 8(%rsi,%rcx,8), %xmm0, %xmm0
    vaddsd (%r10,%rcx,8), %xmm0, %xmm0
    vaddsd (%r11,%rcx,8), %xmm0, %xmm0
    vmulsd %xmm15, %xmm0, %xmm0
    vmovsd %xmm0, (%rdi,%rcx,8)
    inc %rcx
    jmp .Ltail

.Lrowend:
    inc %r14
    add %r8, %rbx
    cmp %r9, %r14
    jb .Lrow

    xchg %r12, %r13                 # swap source and destination
    dec %rbp
    jmp .Lsweep

.Lfinish:
    vzeroupper
.Ldone:
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

    .size jacobi2d, .-jacobi2d

    .section .rodata
    .align 8
.LC0:
    .double 0.2

    .section .note.GNU-stack,"",@progbits
