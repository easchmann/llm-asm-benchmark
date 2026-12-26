    .text
    .globl heat3d
    .type heat3d, @function

# void heat3d(long tsteps, long n, double *A, double *B)
#
# Register use:
#   rbx = 8*n            (byte stride between j-neighbours)
#   rbp = 8*n*n          (byte stride between i-neighbours)
#   r12 = n
#   r13 = src base       (swapped every phase)
#   r14 = dst base       (swapped every phase)
#   r15 = i
#   rdi = j
#   r8  = k
#   rax = src row base, k = 0 for (i,j)
#   rdx = dst row base, k = 0 for (i,j)
#   r9  = src row base for (i, j+1)
#   r10 = src row base for (i, j-1)
#   r11 = src row base for (i+1, j)
#   rcx = src row base for (i-1, j)
#   ymm15 / xmm15 = 0.125 broadcast
#   0(%rsp) = remaining phases (2*tsteps)
#
# Each phase sweeps the interior: first A->B, then B->A.

heat3d:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub $16, %rsp

    test %rdi, %rdi
    jle .Lexit

    lea (%rdi,%rdi), %rax          # phases = 2*tsteps
    mov %rax, 0(%rsp)
    mov %rsi, %r12                 # n
    mov %rdx, %r13                 # src = A
    mov %rcx, %r14                 # dst = B
    lea (,%r12,8), %rbx            # rowB = 8n
    mov %r12, %rbp
    imul %r12, %rbp
    shl $3, %rbp                   # planeB = 8n^2

    movabs $0x3FC0000000000000, %rax   # 0.125
    vmovq %rax, %xmm15
    vbroadcastsd %xmm15, %ymm15

.Lphase:
    mov $1, %r15                   # i = 1
.Li:
    lea 1(%r15), %rax
    cmp %r12, %rax
    jge .Lphase_end

    mov $1, %rdi                   # j = 1
.Lj:
    lea 1(%rdi), %rax
    cmp %r12, %rax
    jge .Lj_end

    # elem index of (i,j,0) = (i*n + j)*n
    mov %r15, %rax
    imul %r12, %rax
    add %rdi, %rax
    imul %r12, %rax

    lea (%r14,%rax,8), %rdx        # dst row base
    lea (%r13,%rax,8), %rax        # src row base

    lea (%rax,%rbx), %r9           # (i, j+1, 0)
    mov %rax, %r10
    sub %rbx, %r10                 # (i, j-1, 0)
    lea (%rax,%rbp), %r11          # (i+1, j, 0)
    mov %rax, %rcx
    sub %rbp, %rcx                 # (i-1, j, 0)

    mov $1, %r8                    # k = 1

    # ---- vector loop: 4 doubles per iteration while k+4 < n ----
.Lkv:
    lea 4(%r8), %rsi
    cmp %r12, %rsi
    jge .Lkv_end

    vmovupd (%rax,%r8,8), %ymm0            # c
    vaddpd %ymm0, %ymm0, %ymm1             # 2c

    # t1 = 0.125 * ((ip - 2c) + im)
    vmovupd (%r11,%r8,8), %ymm2
    vsubpd %ymm1, %ymm2, %ymm2
    vaddpd (%rcx,%r8,8), %ymm2, %ymm2
    vmulpd %ymm15, %ymm2, %ymm2

    # t2 = 0.125 * ((jp - 2c) + jm)
    vmovupd (%r9,%r8,8), %ymm3
    vsubpd %ymm1, %ymm3, %ymm3
    vaddpd (%r10,%r8,8), %ymm3, %ymm3
    vmulpd %ymm15, %ymm3, %ymm3

    # t3 = 0.125 * ((kp - 2c) + km)
    vmovupd 8(%rax,%r8,8), %ymm4
    vsubpd %ymm1, %ymm4, %ymm4
    vaddpd -8(%rax,%r8,8), %ymm4, %ymm4
    vmulpd %ymm15, %ymm4, %ymm4

    # res = ((t1 + t2) + t3) + c
    vaddpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm4, %ymm2, %ymm2
    vaddpd %ymm0, %ymm2, %ymm2
    vmovupd %ymm2, (%rdx,%r8,8)

    add $4, %r8
    jmp .Lkv

    # ---- scalar tail while k+1 < n ----
.Lkv_end:
.Ls:
    lea 1(%r8), %rsi
    cmp %r12, %rsi
    jge .Lk_end

    vmovsd (%rax,%r8,8), %xmm0             # c
    vaddsd %xmm0, %xmm0, %xmm1             # 2c

    vmovsd (%r11,%r8,8), %xmm2
    vsubsd %xmm1, %xmm2, %xmm2
    vaddsd (%rcx,%r8,8), %xmm2, %xmm2
    vmulsd %xmm15, %xmm2, %xmm2

    vmovsd (%r9,%r8,8), %xmm3
    vsubsd %xmm1, %xmm3, %xmm3
    vaddsd (%r10,%r8,8), %xmm3, %xmm3
    vmulsd %xmm15, %xmm3, %xmm3

    vmovsd 8(%rax,%r8,8), %xmm4
    vsubsd %xmm1, %xmm4, %xmm4
    vaddsd -8(%rax,%r8,8), %xmm4, %xmm4
    vmulsd %xmm15, %xmm4, %xmm4

    vaddsd %xmm3, %xmm2, %xmm2
    vaddsd %xmm4, %xmm2, %xmm2
    vaddsd %xmm0, %xmm2, %xmm2
    vmovsd %xmm2, (%rdx,%r8,8)

    inc %r8
    jmp .Ls

.Lk_end:
    inc %rdi
    jmp .Lj

.Lj_end:
    inc %r15
    jmp .Li

.Lphase_end:
    xchg %r13, %r14                # swap src and dst
    subq $1, 0(%rsp)
    jnz .Lphase

.Lexit:
    add $16, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    vzeroupper
    ret

    .size heat3d, .-heat3d

    .section .note.GNU-stack,"",@progbits
