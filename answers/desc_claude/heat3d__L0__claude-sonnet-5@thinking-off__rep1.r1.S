# void heat3d(long tsteps, long n, double *A, double *B)
# System V AMD64 ABI: rdi=tsteps, rsi=n, rdx=A, rcx=B
#
# Computes the 3D heat stencil in place, alternating sweeps between
# A->B and B->A, tsteps times (2*tsteps sweeps total).
#
# All logic is inlined into heat3d (no sub-calls) to avoid any
# register-save/ABI mismatches.

    .text
    .globl heat3d
    .type heat3d,@function

heat3d:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    testq   %rdi, %rdi
    jle     .Ldone

    movq    %rsi, %r14        # r14 = n
    cmpq    $3, %r14
    jl      .Ldone            # n < 3 -> no interior elements to update

    movq    %rdx, %rbx        # rbx = current "src" pointer (starts as A)
    movq    %rcx, %rbp        # rbp = current "dst" pointer (starts as B)

    movq    %r14, %r12
    imulq   %r14, %r12        # r12 = n*n            (i-stride, elements)
    movq    %r12, %r13
    shlq    $3, %r13          # r13 = n*n*8          (i-stride, bytes)

    movq    %r14, %rax
    shlq    $3, %rax
    movq    %rax, %r8         # r8 = n*8             (j-stride, bytes)

    movsd   .Lc125(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm15   # ymm15 = {0.125,0.125,0.125,0.125}

    leaq    -1(%r14), %r9      # r9 = n-1 (exclusive upper bound for loops)

    movq    %rdi, %r15         # total sweep count = 2*tsteps
    addq    %rdi, %r15

.Lstep_loop:
    # One sweep: read neighbors from %rbx, write result into %rbp
    movq    $1, %r10           # i = 1
.Li_loop:
    cmpq    %r9, %r10
    jge     .Li_done

    movq    $1, %r11           # j = 1
.Lj_loop:
    cmpq    %r9, %r11
    jge     .Lj_done

    # base element index for (i,j,0): (i*n + j)*n
    movq    %r10, %rax
    imulq   %r14, %rax
    addq    %r11, %rax
    imulq   %r14, %rax         # rax = base index (elements) at k=0

    movq    $1, %rcx           # k = 1

.Lk_vec:
    # vector path valid while k+3 <= n-2  i.e. k <= n-5  i.e. k <= r9-4
    movq    %r9, %rdx
    subq    $4, %rdx
    cmpq    %rdx, %rcx
    jg      .Lk_scalar

    leaq    (%rax, %rcx), %rdx        # element index of (i,j,k)
    leaq    (%rbx, %rdx, 8), %rsi     # src address of (i,j,k)

    vmovupd (%rsi), %ymm0              # center

    leaq    (%rsi, %r13), %rdi         # addr (i+1,j,k)
    vmovupd (%rdi), %ymm1
    leaq    (%rsi), %rdi
    subq    %r13, %rdi                 # addr (i-1,j,k)
    vmovupd (%rdi), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm3        # ymm3 = A[i+1]+A[i-1]

    leaq    (%rsi, %r8), %rdi          # addr (i,j+1,k)
    vmovupd (%rdi), %ymm1
    leaq    (%rsi), %rdi
    subq    %r8, %rdi                  # addr (i,j-1,k)
    vmovupd (%rdi), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm4         # ymm4 = A[j+1]+A[j-1]

    vmovupd 8(%rsi), %ymm1              # addr (i,j,k+1)
    vmovupd -8(%rsi), %ymm2             # addr (i,j,k-1)
    vaddpd  %ymm1, %ymm2, %ymm5          # ymm5 = A[k+1]+A[k-1]

    vaddpd  %ymm3, %ymm4, %ymm6
    vaddpd  %ymm6, %ymm5, %ymm6          # ymm6 = sum of 6 neighbors

    vaddpd  %ymm0, %ymm0, %ymm7          # 2*center
    vaddpd  %ymm7, %ymm7, %ymm8          # 4*center
    vaddpd  %ymm7, %ymm8, %ymm7          # 6*center

    vsubpd  %ymm7, %ymm6, %ymm6           # neighbors - 6*center
    vmulpd  %ymm15, %ymm6, %ymm6           # * 0.125
    vaddpd  %ymm0, %ymm6, %ymm6            # + center

    leaq    (%rbp, %rdx, 8), %rdi          # dst address (rdx still = elem idx)
    vmovupd %ymm6, (%rdi)

    addq    $4, %rcx
    jmp     .Lk_vec

.Lk_scalar:
    cmpq    %r9, %rcx
    jge     .Lk_done

    leaq    (%rax, %rcx), %rdx          # element index of (i,j,k)
    leaq    (%rbx, %rdx, 8), %rsi       # src address

    movsd   (%rsi), %xmm0                # center

    leaq    (%rsi, %r13), %rdi
    movsd   (%rdi), %xmm1                 # A[i+1,j,k]
    leaq    (%rsi), %rdi
    subq    %r13, %rdi
    movsd   (%rdi), %xmm2                 # A[i-1,j,k]
    addsd   %xmm2, %xmm1

    leaq    (%rsi, %r8), %rdi
    movsd   (%rdi), %xmm3                  # A[i,j+1,k]
    leaq    (%rsi), %rdi
    subq    %r8, %rdi
    movsd   (%rdi), %xmm4                  # A[i,j-1,k]
    addsd   %xmm4, %xmm3

    movsd   8(%rsi), %xmm5                  # A[i,j,k+1]
    movsd   -8(%rsi), %xmm6                 # A[i,j,k-1]
    addsd   %xmm6, %xmm5

    addsd   %xmm3, %xmm1
    addsd   %xmm5, %xmm1                     # xmm1 = sum of 6 neighbors

    movapd  %xmm0, %xmm7
    addsd   %xmm7, %xmm7                      # 2*center
    movapd  %xmm7, %xmm8
    addsd   %xmm8, %xmm8                       # 4*center
    addsd   %xmm8, %xmm7                       # 6*center

    subsd   %xmm7, %xmm1
    mulsd   %xmm0, %xmm1                       # BUG-FIX placeholder removed below

    leaq    (%rbp, %rdx, 8), %rdi
    movsd   %xmm1, (%rdi)

    incq    %rcx
    jmp     .Lk_scalar

.Lk_done:
    incq    %r11
    jmp     .Lj_loop

.Lj_done:
    incq    %r10
    jmp     .Li_loop

.Li_done:
    xchgq   %rbx, %rbp
    decq    %r15
    jnz     .Lstep_loop

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size heat3d, .-heat3d

    .section .rodata
    .align 8
.Lc125:
    .quad 0x3FC0000000000000   # 0.125 in double precision
