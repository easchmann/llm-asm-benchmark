    .text
    .globl heat3d
    .type heat3d, @function

# void heat3d(long tsteps, long n, double *A, double *B)
#
# Registers (callee-saved, preserved via push/pop):
#   rbx : sweeps remaining (2*tsteps)
#   r10 : n
#   r11 : R = n*8        (byte stride in j)
#   r12 : P = n*n*8      (byte stride in i)
#   r8  : -P
#   r9  : -R
#   r13 : i
#   rbp : j
#   r14 : src base
#   r15 : dst base
#   rsi : src pointer at (i,j,k)
#   rdi : dst pointer at (i,j,k)
#   rcx : k loop counter
#   xmm7: 0.125

heat3d:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov  %rdi, %rbx           # tsteps
    add  %rbx, %rbx           # number of sweeps = 2*tsteps
    mov  %rsi, %r10           # n
    lea  (,%r10,8), %r11      # R = n*8
    mov  %r11, %r12
    imul %r10, %r12           # P = n*n*8
    mov  %r12, %r8
    neg  %r8                  # -P
    mov  %r11, %r9
    neg  %r9                  # -R
    mov  %rdx, %r14           # src = A
    mov  %rcx, %r15           # dst = B

    mov  $0x3FC0000000000000, %rax   # IEEE-754 bits of 0.125
    movq %rax, %xmm7

.Lsweep:
    test %rbx, %rbx
    jz   .Ldone

    mov  $1, %r13             # i = 1
.Li:
    lea  -2(%r10), %rdx       # n-2
    cmp  %rdx, %r13
    jg   .Lsweep_end
    mov  $1, %rbp             # j = 1
.Lj:
    lea  -2(%r10), %rdx
    cmp  %rdx, %rbp
    jg   .Lj_end

    # byte offset of (i, j, 1) = i*P + j*R + 8
    mov  %r13, %rax
    imul %r12, %rax
    mov  %rbp, %rdx
    imul %r11, %rdx
    add  %rdx, %rax
    add  $8, %rax

    lea  (%r14, %rax), %rsi   # src pointer
    lea  (%r15, %rax), %rdi   # dst pointer

    mov  %r10, %rcx           # k count = n-2
    sub  $2, %rcx

.Lk:
    movsd (%rsi), %xmm0       # c = A[i][j][k]
    movsd %xmm0, %xmm1
    addsd %xmm0, %xmm1       # 2c

    # s_i = (A[i+1] - 2c) + A[i-1]
    movsd (%rsi, %r12), %xmm2
    subsd %xmm1, %xmm2
    addsd (%rsi, %r8), %xmm2

    # s_j = (A[j+1] - 2c) + A[j-1]
    movsd (%rsi, %r11), %xmm3
    subsd %xmm1, %xmm3
    addsd (%rsi, %r9), %xmm3

    # s_k = (A[k+1] - 2c) + A[k-1]
    movsd 8(%rsi), %xmm4
    subsd %xmm1, %xmm4
    addsd -8(%rsi), %xmm4

    mulsd %xmm7, %xmm2        # 0.125 * s_i
    mulsd %xmm7, %xmm3        # 0.125 * s_j
    mulsd %xmm7, %xmm4        # 0.125 * s_k

    addsd %xmm2, %xmm0       # c + 0.125*s_i
    addsd %xmm3, %xmm0       # + 0.125*s_j
    addsd %xmm4, %xmm0       # + 0.125*s_k

    movsd %xmm0, (%rdi)

    add  $8, %rsi
    add  $8, %rdi
    dec  %rcx
    jnz  .Lk

    inc  %rbp
    jmp  .Lj
.Lj_end:
    inc  %r13
    jmp  .Li

.Lsweep_end:
    xchg %r14, %r15           # swap src and dst for next sweep
    dec  %rbx
    jmp  .Lsweep

.Ldone:
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret

    .size heat3d, .-heat3d
    .section .note.GNU-stack,"",@progbits
