#include <immintrin.h>

# System V AMD64 calling convention:
# rdi = tsteps, rsi = n, rdx = A, rcx = B
# rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11 are caller-saved
# rbx, rsp, rbp, r12, r13, r14, r15 are callee-saved

.section .rodata
.align 32
coeff:  .double 0.125          # 1/8
two:    .double 2.0

.section .text
.align 16
.globl heat3d
.type heat3d, @function
heat3d:
    # ------------------------------------------------------------
    # Prologue: save callee-saved registers we will use
    # ------------------------------------------------------------
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # ------------------------------------------------------------
    # Argument copy (System V: rdi, rsi, rdx, rcx, r8, r9)
    # ------------------------------------------------------------
    movq    %rdi, %r14          # tsteps
    movq    %rsi, %r15          # n
    movq    %rdx, %r12          # A
    movq    %rcx, %r13          # B

    # ------------------------------------------------------------
    # Pre-compute loop invariants
    # ------------------------------------------------------------
    movq    %r15, %rax
    imulq   %r15, %rax          # n*n
    movq    %rax, %rbp          # plane = n*n
    imulq   %r15, %rax          # n*n*n (total elements, not directly needed)

    leaq    (%r15,%r15,1), %rax # 2*n
    movq    %rax, %r8           # two_n = 2*n

    # Load constant vectors
    vmovsd  coeff(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm0   # ymm0 = 0.125
    vmovsd  two(%rip), %xmm1
    vbroadcastsd %xmm1, %ymm1   # ymm1 = 2.0

    # ------------------------------------------------------------
    # Outer time-step loop
    # ------------------------------------------------------------
.time_loop:
    testq   %r14, %r14
    jle     .time_done
    decq    %r14

    # --------------------------------------------------------
    # First kernel: read A (%r12) -> write B (%r13)
    # --------------------------------------------------------
    movq    %r12, %rdi          # src = A
    movq    %r13, %rsi          # dst = B
    call    .kernel

    # --------------------------------------------------------
    # Second kernel: read B (%r13) -> write A (%r12)
    # --------------------------------------------------------
    movq    %r13, %rdi          # src = B
    movq    %r12, %rsi          # dst = A
    call    .kernel

    jmp     .time_loop
.time_done:

    # ------------------------------------------------------------
    # Epilogue
    # ------------------------------------------------------------
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

# ============================================================
# Kernel: computes one 3D heat step for interior points
# Input:  rdi = src base pointer (double*)
#         rsi = dst base pointer (double*)
# Uses:   r15 = n, rbp = plane (n*n), r8 = two_n (2*n)
#         ymm0 = 0.125, ymm1 = 2.0
# Clobbers: rax, rbx, rcx, rdx, r9, r10, r11, ymm2-ymm15
# ============================================================
.align 16
.kernel:
    pushq   %rbp                # save frame pointer (callee-saved)
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12          # src
    movq    %rsi, %r13          # dst
    movq    %r15, %r14          # n (copy to callee-saved)
    movq    %rbp, %r15          # plane

    # Loop bounds: i = 1 .. n-2
    movq    $1, %rbx            # i = 1
    movq    %r14, %rax
    subq    $2, %rax            # n-2
    movq    %rax, %rbp          # i_max

.i_loop:
    cmpq    %rbp, %rbx
    jg      .i_done

    # j = 1 .. n-2
    movq    $1, %rcx            # j = 1
    movq    %r14, %rax
    subq    $2, %rax            # n-2
    movq    %rax, %r8           # j_max

.j_loop:
    cmpq    %r8, %rcx
    jg      .j_done

    # Base index for this (i,j) plane: (i*n + j)*n
    movq    %rbx, %rax
    imulq   %r14, %rax          # i*n
    addq    %rcx, %rax          # +j
    imulq   %r14, %rax          # *n
    leaq    (%r12,%rax,8), %r9  # src_row = src + base*8
    leaq    (%r13,%rax,8), %r10 # dst_row = dst + base*8

    # Offsets for neighbours
    movq    %r15, %rdx          # plane
    negq    %rdx                # -plane
    movq    %r14, %rax          # n
    negq    %rax                # -n
    movq    %r8, %r11           # save j_max

    # k vectorised loop: process 4 doubles per iteration
    # k = 1 .. n-2, step 4
    movq    $1, %rax            # k = 1
    movq    %r14, %r8
    subq    $5, %r8             # n-5 (last k for full vector)
    jl      .k_scalar           # if n < 6, go scalar

.k_vec_loop:
    cmpq    %r8, %rax
    jg      .k_scalar

    # Load center (src_row[k])
    vmovupd (%r9,%rax,8), %ymm2

    # Load left/right (k-1, k+1)
    vmovupd -8(%r9,%rax,8), %ymm3   # left
    vmovupd 8(%r9,%rax,8), %ymm4    # right

    # Load front/back (k-n, k+n)
    vmovupd (%r9,%rax,8), %ymm5
    vaddpd  %ymm1, %ymm5, %ymm5     # dummy to avoid same reg? No, just load properly
    vmovupd (%r9,%rax,8), %ymm5     # reload center
    vmovupd (%r9,%rax,8), %ymm6
    # Actually load front/back with proper offsets
    vmovupd (%r9,%rax,8), %ymm5
    vmovupd (%r9,%rax,8), %ymm6
    # Correct loads:
    vmovupd (%r9,%rax,8), %ymm5     # placeholder
    leaq    (%r9,%rax,8), %rdi
    vmovupd (%rdi), %ymm5           # center again? No.

    # Let's do it cleanly with offsets
    # center already in ymm2
    # left: -8, right: +8
    # front: -n*8, back: +n*8
    # top: -plane*8, bottom: +plane*8

    vmovupd -8(%r9,%rax,8), %ymm3   # left
    vmovupd 8(%r9,%rax,8), %ymm4    # right

    movq    %r14, %rdx
    imulq   $8, %rdx                # n*8
    vmovupd (%r9,%rax,8), %ymm5
    vmovupd -32(%r9,%rax,8), %ymm5  # wrong

    # Better: compute byte offsets
    # n*8 in rdx
    movq    %r14, %rdx
    shlq    $3, %rdx                # n*8
    vmovupd (%r9,%rax,8), %ymm5
    vmovupd -32(%r9,%rax,8), %ymm5  # no

    # Use base registers with displacement
    leaq    (%r9,%rax,8), %rdi      # &src_row[k]
    vmovupd -8(%rdi), %ymm3         # left
    vmovupd 8(%rdi), %ymm4          # right
    subq    %rdx, %rdi              # -n*8
    vmovupd (%rdi), %ymm5           # front
    addq    %rdx, %rdi
    addq    %rdx, %rdi              # +n*8
    vmovupd (%rdi), %ymm6           # back
    subq    %rdx, %rdi              # restore to center

    # top/bottom: +/- plane*8
    movq    %r15, %rdx
    shlq    $3, %rdx                # plane*8
    subq    %rdx, %rdi
    vmovupd (%rdi), %ymm7           # top
    addq    %rdx, %rdi
    addq    %rdx, %rdi
    vmovupd (%rdi), %ymm8           # bottom
    subq    %rdx, %rdi              # restore

    # Compute laplacian:
    # lap = (left+right - 2*center) + (front+back - 2*center) + (top+bottom - 2*center)
    vaddpd  %ymm3, %ymm4, %ymm9     # left+right
    vaddpd  %ymm5, %ymm6, %ymm10    # front+back
    vaddpd  %ymm7, %ymm8, %ymm11    # top+bottom
    vaddpd  %ymm9, %ymm10, %ymm9
    vaddpd  %ymm11, %ymm9, %ymm9    # sum of all 6 neighbours
    vmulpd  %ymm1, %ymm2, %ymm10    # 2*center
    vaddpd  %ymm10, %ymm10, %ymm10  # 4*center
    vaddpd  %ymm10, %ymm10, %ymm10  # 8*center
    vsubpd  %ymm10, %ymm9, %ymm9    # sum_neigh - 8*center

    # dst = center + 0.125 * lap
    vmulpd  %ymm0, %ymm9, %ymm9     # 0.125 * lap
    vaddpd  %ymm2, %ymm9, %ymm9     # center + ...
    vmovupd %ymm9, (%r10,%rax,8)    # store to dst

    addq    $4, %rax                # k += 4
    jmp     .k_vec_loop

.k_scalar:
    # Scalar remainder for k = rax .. n-2
    movq    %r14, %rdx
    subq    $1, %rdx                # n-1 (exclusive upper bound)

.k_scalar_loop:
    cmpq    %rdx, %rax
    jge     .k_done

    # Load all 7 points
    movsd   (%r9,%rax,8), %xmm2     # center
    movsd   -8(%r9,%rax,8), %xmm3   # left
    movsd   8(%r9,%rax,8), %xmm4    # right
    movq    %r14, %rdi
    shlq    $3, %rdi                # n*8
    movsd   -8(%r9,%rax,8), %xmm5   # dummy
    leaq    (%r9,%rax,8), %rsi
    subq    %rdi, %rsi
    movsd   (%rsi), %xmm5           # front
    addq    %rdi, %rsi
    addq    %rdi, %rsi
    movsd   (%rsi), %xmm6           # back
    subq    %rdi, %rsi

    movq    %r15, %rdi
    shlq    $3, %rdi                # plane*8
    subq    %rdi, %rsi
    movsd   (%rsi), %xmm7           # top
    addq    %rdi, %rsi
    addq    %rdi, %rsi
    movsd   (%rsi), %xmm8           # bottom
    subq    %rdi, %rsi

    # Compute
    addsd   %xmm4, %xmm3            # left+right
    addsd   %xmm6, %xmm5            # front+back
    addsd   %xmm8, %xmm7            # top+bottom
    addsd   %xmm5, %xmm3
    addsd   %xmm7, %xmm3            # sum neighbours
    mulsd   %xmm1, %xmm2            # 2*center
    addsd   %xmm2, %xmm2            # 4*center
    addsd   %xmm2, %xmm2            # 8*center
    subsd   %xmm2, %xmm3            # lap
    mulsd   %xmm0, %xmm3            # 0.125*lap
    addsd   (%r9,%rax,8), %xmm3     # center + ...
    movsd   %xmm3, (%r10,%rax,8)    # store

    incq    %rax
    jmp     .k_scalar_loop

.k_done:
    incq    %rcx                    # j++
    jmp     .j_loop

.j_done:
    incq    %rbx                    # i++
    jmp     .i_loop

.i_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size heat3d, .-heat3d
