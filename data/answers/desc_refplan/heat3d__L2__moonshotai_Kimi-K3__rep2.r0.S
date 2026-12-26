# heat3d:  3-D heat equation 7-point stencil, double buffered.
#
#   void heat3d(long tsteps, long n, double *A, double *B)
#
# System V AMD64:  rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Runs 2*tsteps half-steps:  dst = src + 0.125*(Di src + Dj src + Dk src)
# on interior points (1 <= i,j,k <= n-2), swapping src/dst each half-step
# (A -> B, then B -> A, ...).  Boundary elements are never written.
#
# Register use inside the loops:
#   rdi = half-steps remaining          rsi = n
#   rdx = src, rcx = dst (swapped)      r15 = 8*n*n (i-plane stride)
#   r8 = i, r9 = j, r10 = k             r11 = k-bound / i,j-bound
#   rax = src row (i ,j ,*)             r14 = dst row (i ,j ,*)
#   rbx = src row (i-1,j,*)             rbp = src row (i+1,j,*)
#   r12 = src row (i ,j-1,*)            r13 = src row (i ,j+1,*)
#   ymm15 = 0.125 broadcast, ymm0-ymm4 / xmm0-xmm4 = temporaries

    .text
    .globl  heat3d
    .type   heat3d, @function

    .section .rodata
    .p2align 3
.LC_eighth:
    .quad   0x3fc0000000000000          # 0.125

    .text
heat3d:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    add     %rdi, %rdi                  # 2*tsteps half-steps
    mov     %rsi, %rax
    imul    %rsi, %rax                  # n*n
    lea     (,%rax,8), %r15             # r15 = 8*n*n  (i-plane stride)
    vbroadcastsd .LC_eighth(%rip), %ymm15

.Lhalfstep:
    mov     $1, %r8                     # i = 1
.Li_loop:
    mov     $1, %r9                     # j = 1
.Lj_loop:
    # rax = byte offset of row (i,j,0): 8*((i*n + j)*n)
    mov     %r8, %rax
    imul    %rsi, %rax
    add     %r9, %rax
    imul    %rsi, %rax
    shl     $3, %rax
    lea     (%rcx,%rax), %r14           # dst row (i,j,*)
    add     %rdx, %rax                  # src row (i,j,*)
    mov     %rax, %rbx
    sub     %r15, %rbx                  # src row (i-1,j,*)
    mov     %rax, %rbp
    add     %r15, %rbp                  # src row (i+1,j,*)
    mov     %rax, %r12
    mov     %rax, %r13
    lea     (,%rsi,8), %r10             # 8*n
    sub     %r10, %r12                  # src row (i,j-1,*)
    add     %r10, %r13                  # src row (i,j+1,*)

    mov     $1, %r10                    # k = 1
    lea     -2(%rsi), %r11
    and     $-4, %r11
    add     $1, %r11                    # end of vector k-range: 1+((n-2)&-4)
    cmp     %r11, %r10
    jae     .Lscalar_setup

    .p2align 4
.Lk_vec:
    vmovupd (%rax,%r10,8), %ymm0          # c = src[i][j][k..k+3]
    vaddpd  %ymm0, %ymm0, %ymm4           # 2*c
    vmovupd (%rbp,%r10,8), %ymm1
    vsubpd  %ymm4, %ymm1, %ymm1
    vaddpd  (%rbx,%r10,8), %ymm1, %ymm1   # d_i = (i+1) - 2c + (i-1)
    vmovupd (%r13,%r10,8), %ymm2
    vsubpd  %ymm4, %ymm2, %ymm2
    vaddpd  (%r12,%r10,8), %ymm2, %ymm2   # d_j = (j+1) - 2c + (j-1)
    vmovupd 8(%rax,%r10,8), %ymm3
    vsubpd  %ymm4, %ymm3, %ymm3
    vaddpd  -8(%rax,%r10,8), %ymm3, %ymm3 # d_k = (k+1) - 2c + (k-1)
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1           # (d_i + d_j) + d_k
    vmulpd  %ymm15, %ymm1, %ymm1          # * 0.125
    vaddpd  %ymm0, %ymm1, %ymm1           # + c
    vmovupd %ymm1, (%r14,%r10,8)
    add     $4, %r10
    cmp     %r11, %r10
    jb      .Lk_vec

.Lscalar_setup:
    lea     -1(%rsi), %r11                # scalar end = n-1 (also i/j bound)
    cmp     %r11, %r10
    jae     .Lk_done
.Lk_scalar:
    vmovsd  (%rax,%r10,8), %xmm0
    vaddsd  %xmm0, %xmm0, %xmm4
    vmovsd  (%rbp,%r10,8), %xmm1
    vsubsd  %xmm4, %xmm1, %xmm1
    vaddsd  (%rbx,%r10,8), %xmm1, %xmm1
    vmovsd  (%r13,%r10,8), %xmm2
    vsubsd  %xmm4, %xmm2, %xmm2
    vaddsd  (%r12,%r10,8), %xmm2, %xmm2
    vmovsd  8(%rax,%r10,8), %xmm3
    vsubsd  %xmm4, %xmm3, %xmm3
    vaddsd  -8(%rax,%r10,8), %xmm3, %xmm3
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1
    vmulsd  %xmm15, %xmm1, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r14,%r10,8)
    add     $1, %r10
    cmp     %r11, %r10
    jb      .Lk_scalar

.Lk_done:
    add     $1, %r9                       # j++
    cmp     %r11, %r9                     # while j < n-1
    jb      .Lj_loop
    add     $1, %r8                       # i++
    cmp     %r11, %r8                     # while i < n-1
    jb      .Li_loop

    mov     %rdx, %rax                    # swap src/dst
    mov     %rcx, %rdx
    mov     %rax, %rcx

    sub     $1, %rdi
    jne     .Lhalfstep

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size   heat3d, .-heat3d

    .section .note.GNU-stack,"",@progbits
