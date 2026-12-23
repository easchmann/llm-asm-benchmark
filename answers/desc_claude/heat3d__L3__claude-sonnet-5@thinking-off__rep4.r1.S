# void heat3d(long tsteps, long n, double *A, double *B)
# System V AMD64 ABI: rdi=tsteps, rsi=n, rdx=A, rcx=B
#
# Repeats 2*tsteps sweeps (A->B then B->A, tsteps times), computing for every interior
# point (1 <= i,j,k <= n-2):
#   dst[i,j,k] = src[i,j,k] + 0.125 * ( src[i-1,j,k] + src[i+1,j,k]
#                                      + src[i,j-1,k] + src[i,j+1,k]
#                                      + src[i,j,k-1] + src[i,j,k+1]
#                                      - 6*src[i,j,k] )
# Boundary elements are never modified.

.text
.globl heat3d
.type heat3d,@function

heat3d:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub $16, %rsp            # [0]=stride_i_bytes(n*n*8)  [8]=stride_j_bytes(n*8)

    cmp $1, %rdi
    jl .Lh_ret
    cmp $3, %rsi
    jl .Lh_ret

    mov %rsi, %r15             # r15 = n
    mov %rdx, %r14              # r14 = A
    mov %rcx, %r13               # r13 = B

    mov %r15, %rbx                 # rbx = n
    sub $2, %rbx                     # rbx = n-2
    cmp $1, %rbx
    jl .Lh_ret

    mov %r15, %rax
    imul %r15, %rax                     # rax = n*n
    shl $3, %rax
    mov %rax, 0(%rsp)                      # stride_i_bytes

    mov %r15, %rax
    shl $3, %rax
    mov %rax, 8(%rsp)                         # stride_j_bytes

    mov %rdi, %rbp
    add %rbp, %rbp                               # rbp = total sweeps (2*tsteps)

    vbroadcastsd .Lh_eighth(%rip), %ymm15            # ymm15 = 0.125 broadcast
    vbroadcastsd .Lh_six(%rip), %ymm14                 # ymm14 = 6.0 broadcast

    xor %rdi, %rdi                                       # sweep index = 0

.Lh_sweep_loop:
    cmp %rbp, %rdi
    jge .Lh_ret

    mov %rdi, %rax
    and $1, %rax
    jnz .Lh_srcB

    mov %r14, %r8               # src = A
    mov %r13, %r9                 # dst = B
    jmp .Lh_dirs_done

.Lh_srcB:
    mov %r13, %r8                   # src = B
    mov %r14, %r9                     # dst = A

.Lh_dirs_done:
    mov $1, %r10                        # i = 1

.Lh_i_loop:
    cmp %rbx, %r10
    jg .Lh_i_done

    mov $1, %r11                            # j = 1

.Lh_j_loop:
    cmp %rbx, %r11
    jg .Lh_j_done

    # idx0 = (i*n + j)*n   (element offset of k=0 within this row)
    mov %r10, %rax
    imul %r15, %rax
    add %r11, %rax
    imul %r15, %rax

    lea (%r8,%rax,8), %rsi            # rsi -> &src[i,j,0]
    lea (%r9,%rax,8), %rdx              # rdx -> &dst[i,j,0]

    mov $1, %rcx                           # k = 1

.Lh_k_vec_loop:
    lea 3(%rcx), %rax
    cmp %rbx, %rax
    jg .Lh_k_scalar_loop

    vmovupd (%rsi,%rcx,8), %ymm0            # center

    vmovupd -8(%rsi,%rcx,8), %ymm1
    vaddpd  8(%rsi,%rcx,8), %ymm1, %ymm1     # k-1 + k+1

    mov 8(%rsp), %r12
    neg %r12
    add %rsi, %r12
    vmovupd (%r12,%rcx,8), %ymm2             # j-1
    mov 8(%rsp), %r12
    add %rsi, %r12
    vaddpd (%r12,%rcx,8), %ymm2, %ymm2         # + j+1

    mov 0(%rsp), %r12
    neg %r12
    add %rsi, %r12
    vmovupd (%r12,%rcx,8), %ymm3               # i-1
    mov 0(%rsp), %r12
    add %rsi, %r12
    vaddpd (%r12,%rcx,8), %ymm3, %ymm3           # + i+1

    vaddpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm3, %ymm1, %ymm1                    # ymm1 = sum of 6 neighbors

    vmulpd %ymm14, %ymm0, %ymm4                     # 6*center
    vsubpd %ymm4, %ymm1, %ymm1                        # neighbors - 6*center
    vmulpd %ymm15, %ymm1, %ymm1                         # *0.125
    vaddpd %ymm0, %ymm1, %ymm1                            # + center

    vmovupd %ymm1, (%rdx,%rcx,8)

    add $4, %rcx
    jmp .Lh_k_vec_loop

.Lh_k_scalar_loop:
    cmp %rbx, %rcx
    jg .Lh_k_done

    vmovsd (%rsi,%rcx,8), %xmm0

    vmovsd -8(%rsi,%rcx,8), %xmm1
    vaddsd 8(%rsi,%rcx,8), %xmm1, %xmm1

    mov 8(%rsp), %r12
    neg %r12
    add %rsi, %r12
    vmovsd (%r12,%rcx,8), %xmm2
    mov 8(%rsp), %r12
    add %rsi, %r12
    vaddsd (%r12,%rcx,8), %xmm2, %xmm2

    mov 0(%rsp), %r12
    neg %r12
    add %rsi, %r12
    vmovsd (%r12,%rcx,8), %xmm3
    mov 0(%rsp), %r12
    add %rsi, %r12
    vaddsd (%r12,%rcx,8), %xmm3, %xmm3

    vaddsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm3, %xmm1, %xmm1

    vmulsd %xmm14, %xmm0, %xmm4
    vsubsd %xmm4, %xmm1, %xmm1

    vmulsd %xmm15, %xmm1, %xmm1
    vaddsd %xmm0, %xmm1, %xmm1

    vmovsd %xmm1, (%rdx,%rcx,8)

    inc %rcx
    jmp .Lh_k_scalar_loop

.Lh_k_done:
    inc %r11
    jmp .Lh_j_loop

.Lh_j_done:
    inc %r10
    jmp .Lh_i_loop

.Lh_i_done:
    inc %rdi
    jmp .Lh_sweep_loop

.Lh_ret:
    vzeroupper
    add $16, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

.Lh_end_heat3d:
.size heat3d, .Lh_end_heat3d - heat3d

.section .rodata
.align 8
.Lh_eighth:
    .quad 0x3FC0000000000000      # 0.125
.Lh_six:
    .quad 0x4018000000000000       # 6.0
