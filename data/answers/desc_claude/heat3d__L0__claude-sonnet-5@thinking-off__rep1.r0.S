# void heat3d(long tsteps, long n, double *A, double *B)
# System V AMD64 ABI: rdi=tsteps, rsi=n, rdx=A, rcx=B
#
# Implements the 3D heat stencil as described, swapping A and B each
# timestep (one sweep computes B from A, the next computes A from B).
#
# Inner loop over k is vectorized with AVX (4 doubles per iteration),
# with a scalar remainder loop for leftover elements.

    .text
    .globl heat3d
    .type heat3d,@function

heat3d:
    # Save callee-saved regs we will use
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp        # keep stack 16-byte aligned (6 pushes = even, +8 for alignment safety)

    # Arguments
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B

    testq   %rdi, %rdi
    jle     .Ldone

    movq    %rsi, %r8        # n
    cmpq    $3, %r8
    jl      .Ldone            # n < 3 -> no interior, nothing to do

    movq    %rdi, %r9         # tsteps counter
    movq    %rdx, %r10        # srcA pointer (current "A" role)
    movq    %rcx, %r11        # srcB pointer (current "B" role)

    # constant 0.125 broadcast into ymm15 and xmm14
    movsd   .Lc125(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm15
    movsd   %xmm0, %xmm14

.Lstep_loop:
    # First sub-step: compute into r11 (dest) from r10 (src)
    movq    %r10, %rdi        # src
    movq    %r11, %rsi        # dst
    movq    %r8, %rdx         # n
    call    heat3d_sweep

    # swap roles: next sweep writes into r10 from r11
    movq    %r10, %rax
    movq    %r11, %r10
    movq    %rax, %r11

    movq    %r11, %rdi
    movq    %r10, %rsi
    movq    %r8, %rdx
    call    heat3d_sweep

    movq    %r10, %rax
    movq    %r11, %r10
    movq    %rax, %r11

    decq    %r9
    jnz     .Lstep_loop

.Ldone:
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size heat3d, .-heat3d

# -------------------------------------------------------------------
# static helper: heat3d_sweep(double *src, double *dst, long n)
# rdi = src, rsi = dst, rdx = n
# Computes one full sweep (the inner triple loop) writing dst from src.
# Uses registers: rdi=src, rsi=dst, rdx=n; local regs r12..r15, rbx, rbp, rax, rcx, r8-r11 as scratch.
# This is a local (non-exported) helper, called only from heat3d above.
# -------------------------------------------------------------------
heat3d_sweep:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %r9             # align stack (7 pushes -> odd, add one more push to be even)
    # Now stack: after push of r9 we have 7 pushes total (rbx,rbp,r12,r13,r14,r15,r9) = 7*8=56, plus return addr 8 = 64 bytes -> 16-aligned. Good.

    # rdi = src, rsi = dst, rdx = n
    movq    %rdi, %r12        # src
    movq    %rsi, %r13        # dst
    movq    %rdx, %r14        # n

    # n*n for stride of i
    movq    %r14, %rax
    imulq   %r14, %rax
    movq    %rax, %r15        # r15 = n*n  (stride for i index, in elements)

    # loop bounds: i from 1 to n-2 inclusive
    movq    $1, %rbx          # i
.Li_loop:
    cmpq    %rbx, %r14
    jle     .Li_done
    leaq    -1(%r14), %rax
    cmpq    %rax, %rbx
    jge     .Li_done

    movq    $1, %rbp          # j
.Lj_loop:
    leaq    -1(%r14), %rax
    cmpq    %rax, %rbp
    jge     .Lj_done

    # Compute base element offset (in doubles) for (i,j,0): ((i*n + j)*n + 0)
    movq    %rbx, %r8
    imulq   %r14, %r8         # i*n
    addq    %rbp, %r8         # i*n + j
    imulq   %r14, %r8         # (i*n+j)*n
    # r8 = base index for k=0 at this i,j

    # k loop: from 1 to n-2
    movq    $1, %r9           # k
    leaq    -1(%r14), %r10    # kmax = n-1 (exclusive bound, k < n-1)

    # Compute vector loop end: process while (k+4 <= n-1) i.e. k <= n-5
    # We'll do scalar fallback with AVX 4-wide where possible.
.Lk_vec_loop:
    # check if we can do 4 at once: need k+3 <= n-2  => k <= n-5
    movq    %r10, %rax
    subq    $4, %rax          # n-1-4 = n-5
    cmpq    %rax, %r9
    jg      .Lk_scalar_loop

    # addresses: elem index = r8 + k
    leaq    (%r8, %r9), %rcx         # rcx = index for (i,j,k)
    leaq    (%r12, %rcx, 8), %rdi    # src base ptr for (i,j,k)

    # center: src[i,j,k] (4 doubles)
    vmovupd (%rdi), %ymm0            # center

    # i+1, i-1 : offset by +-r15*8
    movq    %r15, %rax
    shlq    $3, %rax                 # r15*8 (byte stride for i)
    leaq    (%rdi, %rax), %rdx
    vmovupd (%rdx), %ymm1             # A[i+1,j,k]
    negq    %rax
    leaq    (%rdi, %rax), %rdx
    vmovupd (%rdx), %ymm2             # A[i-1,j,k]
    vaddpd  %ymm1, %ymm2, %ymm3       # ymm3 = Aip1 + Aim1

    # j+1, j-1: offset by +- n*8
    movq    %r14, %rax
    shlq    $3, %rax                  # n*8
    leaq    (%rdi, %rax), %rdx
    vmovupd (%rdx), %ymm1              # A[i,j+1,k]
    negq    %rax
    leaq    (%rdi, %rax), %rdx
    vmovupd (%rdx), %ymm2              # A[i,j-1,k]
    vaddpd  %ymm1, %ymm2, %ymm4         # ymm4 = Ajp1 + Ajm1

    # k+1, k-1: unaligned loads shifted by 1 double
    vmovupd 8(%rdi), %ymm1              # A[i,j,k+1]
    vmovupd -8(%rdi), %ymm2             # A[i,j,k-1]
    vaddpd  %ymm1, %ymm2, %ymm5          # ymm5 = Akp1 + Akm1

    # sum of neighbor sums
    vaddpd  %ymm3, %ymm4, %ymm6
    vaddpd  %ymm6, %ymm5, %ymm6          # ymm6 = sum of all 6 neighbors

    # 6*center
    vmovapd %ymm0, %ymm7
    vaddpd  %ymm7, %ymm7, %ymm7          # 2*center
    vaddpd  %ymm7, %ymm7, %ymm8          # 4*center
    vaddpd  %ymm7, %ymm8, %ymm7          # 6*center  (2+4=6)

    vsubpd  %ymm7, %ymm6, %ymm6          # neighbors - 6*center
    vmulpd  %ymm15, %ymm6, %ymm6          # * 0.125
    vaddpd  %ymm0, %ymm6, %ymm6           # + center

    # store to dst
    leaq    (%r13, %rcx, 8), %rsi
    vmovupd %ymm6, (%rsi)

    addq    $4, %r9
    jmp     .Lk_vec_loop

.Lk_scalar_loop:
    cmpq    %r10, %r9
    jge     .Lk_done

    leaq    (%r8, %r9), %rcx           # index (i,j,k)
    leaq    (%r12, %rcx, 8), %rdi      # src ptr

    movsd   (%rdi), %xmm0               # center

    movq    %r15, %rax
    shlq    $3, %rax
    leaq    (%rdi, %rax), %rdx
    movsd   (%rdx), %xmm1                # i+1
    negq    %rax
    leaq    (%rdi, %rax), %rdx
    movsd   (%rdx), %xmm2                # i-1
    addsd   %xmm2, %xmm1

    movq    %r14, %rax
    shlq    $3, %rax
    leaq    (%rdi, %rax), %rdx
    movsd   (%rdx), %xmm3                 # j+1
    negq    %rax
    leaq    (%rdi, %rax), %rdx
    movsd   (%rdx), %xmm4                 # j-1
    addsd   %xmm4, %xmm3

    movsd   8(%rdi), %xmm5                 # k+1
    movsd   -8(%rdi), %xmm6                # k-1
    addsd   %xmm6, %xmm5

    addsd   %xmm3, %xmm1
    addsd   %xmm5, %xmm1                    # xmm1 = sum of 6 neighbors

    movapd  %xmm0, %xmm7
    addsd   %xmm7, %xmm7                     # 2*center
    movapd  %xmm7, %xmm8
    addsd   %xmm8, %xmm8                      # 4*center
    addsd   %xmm8, %xmm7                      # 6*center

    subsd   %xmm7, %xmm1
    mulsd   %xmm14, %xmm1
    addsd   %xmm0, %xmm1

    leaq    (%r13, %rcx, 8), %rsi
    movsd   %xmm1, (%rsi)

    incq    %r9
    jmp     .Lk_scalar_loop

.Lk_done:
    incq    %rbp
    jmp     .Lj_loop

.Lj_done:
    incq    %rbx
    jmp     .Li_loop

.Li_done:
    pop     %r9
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size heat3d_sweep, .-heat3d_sweep

    .section .rodata
    .align 8
.Lc125:
    .quad 0x3FC0000000000000   # 0.125 in double precision
