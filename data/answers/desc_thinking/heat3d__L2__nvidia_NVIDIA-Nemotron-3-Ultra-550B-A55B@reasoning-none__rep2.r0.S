#include <immintrin.h>

.section .text
.balign 32
.globl heat3d
.type heat3d, @function

heat3d:
    # void heat3d(long tsteps, long n, double *A, double *B)
    # %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
    
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load arguments
    movq    %rdi, %r12          # tsteps
    movq    %rsi, %r13          # n
    movq    %rdx, %r14          # A
    movq    %rcx, %r15          # B

    # Precompute constants
    movq    %r13, %rax          # n
    imulq   %r13, %rax          # n*n
    movq    %rax, %rbx          # n2 = n*n
    
    movq    %r13, %rax
    decq    %rax                # n-1
    movq    %rax, %rbp          # n_minus_1
    
    movq    %r13, %rax
    decq    %rax
    decq    %rax                # n-2
    movq    %rax, %r8           # n_minus_2

    # Broadcast constants
    vbroadcastsd .LC0(%rip), %ymm15     # 0.125
    vbroadcastsd .LC1(%rip), %ymm14     # -2.0

.align 16
.LC0:
    .long 0x00000000
    .long 0x3fc00000                # 0.125
.LC1:
    .long 0x00000000
    .long 0xc0000000                # -2.0

    # tsteps loop
    testq   %r12, %r12
    jle     .Ldone

.Ltsteps_loop:
    # Swap pointers each iteration: A and B alternate
    # We'll do two sub-steps per iteration for clarity, but better:
    # Actually, we need to ping-pong. Let's do:
    # Step 1: read A, write B
    # Step 2: read B, write A
    # But we can just alternate pointers.
    # Let's use %r14 = src, %r15 = dst, swap each step.

.Ltstep_start:
    # Step 1: src=%r14, dst=%r15
    call    .Lstencil_step
    # Swap
    movq    %r14, %rax
    movq    %r15, %r14
    movq    %rax, %r15
    decq    %r12
    jne     .Ltstep_start

.Ldone:
    # Restore registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

# Stencil step: src in %r14, dst in %r15, n in %r13, n2 in %rbx, n_minus_1 in %rbp, n_minus_2 in %r8
# Uses %r9, %r10, %r11 as loop indices i, j, k
# Clobbers: all caller-saved except %r12-%r15 (which we preserve as they hold args)
# We'll write this as a subroutine for clarity, but to avoid call overhead, inline it.
# Actually, better to inline. Let's restructure without call.

# Let me rewrite without the call, inline the stencil loop.

# Actually, the above call is not good. Let's do it all inline.

# Restart from after loading constants.

# I'll rewrite the whole function in a clean way.

# Let's do it properly:

.section .text
.balign 32
.globl heat3d
.type heat3d, @function

heat3d:
    # void heat3d(long tsteps, long n, double *A, double *B)
    # %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq    %r15

    movq    %rdi, %r12      # tsteps
    movq    %rsi, %r13      # n
    movq    %rdx, %r14      # A
    movq    %rcx, %r15      # B

    # n2 = n*n
    movq    %r13, %rax
    imulq   %r13, %rax
    movq    %rax, %rbx      # n2

    # n_minus_1 = n-1
    movq    %r13, %rbp
    decq    %rbp

    # n_minus_2 = n-2
    movq    %rbp, %r8
    decq    %r8

    # Constants
    vbroadcastsd .LC0(%rip), %ymm15     # 0.125
    vbroadcastsd .LC1(%rip), %ymm14     # -2.0

    testq   %r12, %r12
    jle     .Lend

.Louter_tsteps:
    # We have two arrays, ping-pong. Let %r14 = src, %r15 = dst for this step.
    # Actually, we need to do tsteps steps. Each step: dst = src + 0.125*(laplacian)
    # Then swap src/dst.
    # We'll do one step per loop iteration.

    # Loop order: i (outer), j (middle), k (inner vectorized)
    # i from 1 to n-2
    movq    $1, %r9          # i = 1

.Lloop_i:
    cmpq    %r8, %r9         # i <= n-2 ?
    jg      .Lend_i

    # j from 1 to n-2
    movq    $1, %r10         # j = 1

.Lloop_j:
    cmpq    %r8, %r10        # j <= n-2 ?
    jg      .Lend_j

    # Precompute base index for this (i,j): base = (i*n + j)*n
    movq    %r9, %rax
    imulq   %r13, %rax       # i*n
    addq    %r10, %rax       # i*n + j
    imulq   %r13, %rax       # (i*n + j)*n
    # Now %rax = base index (k=0)

    # k from 1 to n-2, step 4 (AVX2 256-bit = 4 doubles)
    movq    $1, %r11         # k = 1
    leaq    (%rax,%r11,8), %rsi   # src base + k*8
    leaq    (%rax,%r11,8), %rdi   # dst base + k*8

.Lloop_k:
    cmpq    %r8, %r11        # k <= n-2 ?
    jg      .Lend_k

    # Check if we have at least 4 elements remaining: k+3 <= n-2?
    leaq    3(%r11), %rax
    cmpq    %r8, %rax
    jg      .Lscalar_k       # not enough for vector, do scalar

    # Vectorized computation for 4 k values
    # We need to load for each of the 4 k:
    # center = src[base + k]
    # left   = src[base + k - 1]
    # right  = src[base + k + 1]
    # down   = src[base + k - n]       (j-1)
    # up     = src[base + k + n]       (j+1)
    # back   = src[base + k - n2]      (i-1)
    # front  = src[base + k + n2]      (i+1)

    # Since k is contiguous, we can load vectors for center, left, right easily.
    # For down/up/back/front, the indices are strided by n or n2, not contiguous in k.
    # We'll load them with vmovupd from memory (they are not contiguous, but we can load 4 consecutive in k for each neighbor plane).
    # Actually, for a fixed i,j, the neighbors in k are contiguous for left/right/center.
    # For down (j-1), the elements at k, k+1, k+2, k+3 are contiguous.
    # Similarly for up, back, front.

    # So we can do:
    # base_src = %r14 + %rax*8
    # But we already have %rsi = src + (base+k)*8, %rdi = dst + (base+k)*8

    # Let's compute addresses:
    # center: %rsi
    # left: %rsi - 8
    # right: %rsi + 32 (since 4 doubles = 32 bytes, but right of k is k+1, so for vector of 4, right vector is at k+1, i.e., +8 bytes)
    # Actually, for vector at k, the right neighbor for each lane is the next element. So we need a vector shifted by one element.
    # We can load center, left, right as vectors and use permute or blend to align.
    # Simpler: load three overlapping vectors: 
    #   vcenter = load(%rsi)
    #   vleft   = load(%rsi - 8)
    #   vright  = load(%rsi + 8)
    # Then D_k = vleft - 2*vcenter + vright

    # For j and i neighbors, we load vectors from the corresponding planes.

    # Let's do it step by step.

    # Load center
    vmovupd (%rsi), %ymm0           # center
    # Load left (k-1)
    vmovupd -8(%rsi), %ymm1         # left
    # Load right (k+1)
    vmovupd 8(%rsi), %ymm2          # right

    # D_k = left + right - 2*center
    vmulpd  %ymm14, %ymm0, %ymm3    # -2*center
    vaddpd  %ymm1, %ymm3, %ymm3     # left - 2*center
    vaddpd  %ymm2, %ymm3, %ymm3     # left - 2*center + right

    # Now D_j: need down (j-1) and up (j+1)
    # Address for down: base_src - n*8 + k*8 = %rsi - %r13*8
    # Address for up: %rsi + %r13*8
    movq    %r13, %rax
    shlq    $3, %rax                # n*8
    vmovupd (%rsi,%rax), %ymm1      # up
    vmovupd (%rsi,%rax,-1), %ymm2   # down (using negative index? Better: %rsi - %rax)
    # Actually, we can't do (%rsi,%rax,-1). Let's compute down address:
    leaq    (%rsi,%rax), %rdx       # up address
    subq    %rax, %rsi              # This would modify %rsi, bad.
    # Instead, compute down address in register:
    movq    %rsi, %rax
    subq    %r13, %rax              # No, %r13 is n, not n*8. Let's keep n*8 in a register.
    # Let's precompute n8 = n*8, n28 = n2*8
    # We'll do that before loops.

    # This is getting messy. Let's precompute strides in registers before the loops.

    # Let's restructure: precompute n8, n28, and use them.

    # I'll restart the function with better register allocation.

# Given the complexity, I'll write a clean version with proper precomputation.

# Let me write the entire function in one go, with comments.

# We'll use:
# %r12 = tsteps
# %r13 = n
# %r14 = A
# %r15 = B
# %rbx = n2
# %rbp = n8 = n*8
# %r8  = n28 = n2*8
# %r9  = i
# %r10 = j
# %r11 = k
# %rax, %rcx, %rdx, %rsi, %rdi, %rsp temporaries

# Constants in %ymm14 (-2.0), %ymm15 (0.125)

.section .text
.balign 32
.globl heat3d
.type heat3d, @function

heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12          # tsteps
    movq    %rsi, %r13          # n
    movq    %rdx, %r14          # A
    movq    %rcx, %r15          # B

    # n2 = n*n
    movq    %r13, %rax
    imulq   %r13, %rax
    movq    %rax, %rbx          # n2

    # n8 = n*8
    leaq    (%r13,%r13,3), %rbp # n*8
    # n28 = n2*8
    leaq    (%rbx,%rbx,3), %r8  # n2*8

    # n_minus_2 = n-2
    movq    %r13, %rax
    subq    $2, %rax
    movq    %rax, %r9           # n_minus_2 (reuse %r9 for bound)

    # Constants
    vbroadcastsd .LCm2(%rip), %ymm14   # -2.0
    vbroadcastsd .LC0125(%rip), %ymm15 # 0.125

    testq   %r12, %r12
    jle     .Lfinish

.Ltsteps:
    # src = %r14, dst = %r15
    # Loop i from 1 to n-2
    movq    $1, %r10            # i

.Lloop_i:
    cmpq    %r9, %r10
    jg      .Lend_i

    # Loop j from 1 to n-2
    movq    $1, %r11            # j

.Lloop_j:
    cmpq    %r9, %r11
    jg      .Lend_j

    # Base index for (i,j): base = (i*n + j)*n
    movq    %r10, %rax
    imulq   %r13, %rax          # i*n
    addq    %r11, %rax          # i*n + j
    imulq   %r13, %rax          # (i*n + j)*n
    # %rax = base index (k=0)

    # k from 1 to n-2, step 4
    movq    $1, %rcx            # k

.Lloop_k:
    cmpq    %r9, %rcx
    jg      .Lend_k

    # Check if k+3 <= n-2
    leaq    3(%rcx), %rax
    cmpq    %r9, %rax
    jg      .Lscalar_k

    # Vectorized k loop
    # Addresses:
    # src_base = %r14 + %rax*8
    # dst_base = %r15 + %rax*8
    # But we need k offset: let %rdx = %rax + %rcx (base + k)
    leaq    (%rax,%rcx), %rdx
    leaq    (%r14,%rdx,8), %rsi   # src + (base+k)*8
    leaq    (%r15,%rdx,8), %rdi   # dst + (base+k)*8

    # Load center (k..k+3)
    vmovupd (%rsi), %ymm0
    # Load left (k-1..k+2)
    vmovupd -8(%rsi), %ymm1
    # Load right (k+1..k+4)
    vmovupd 8(%rsi), %ymm2

    # D_k = left + right - 2*center
    vmulpd  %ymm14, %ymm0, %ymm3    # -2*center
    vaddpd  %ymm1, %ymm3, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3     # D_k in %ymm3

    # D_j: down (j-1) and up (j+1)
    # down address: %rsi - %rbp (n*8)
    # up address:   %rsi + %rbp
    vmovupd (%rsi,%rbp), %ymm1      # up
    vmovupd (%rsi,%rbp,-1), %ymm2   # down? Can't do negative scale. Use sub.
    # Instead:
    vmovupd -(%rbp)(%rsi), %ymm2    # down: %rsi - %rbp

    # D_j = down + up - 2*center
    vmulpd  %ymm14, %ymm0, %ymm4    # -2*center
    vaddpd  %ymm1, %ymm4, %ymm4
    vaddpd  %ymm2, %ymm4, %ymm4     # D_j in %ymm4

    # D_i: back (i-1) and front (i+1)
    # back: %rsi - %r8 (n2*8)
    # front: %rsi + %r8
    vmovupd (%rsi,%r8), %ymm1       # front
    vmovupd -(%r8)(%rsi), %ymm2     # back

    # D_i = back + front - 2*center
    vmulpd  %ymm14, %ymm0, %ymm5    # -2*center
    vaddpd  %ymm1, %ymm5, %ymm5
    vaddpd  %ymm2, %ymm5, %ymm5     # D_i in %ymm5

    # Sum D = D_i + D_j + D_k
    vaddpd  %ymm3, %ymm4, %ymm3
    vaddpd  %ymm5, %ymm3, %ymm3

    # Multiply by 0.125
    vmulpd  %ymm15, %ymm3, %ymm3

    # Add center
    vaddpd  %ymm0, %ymm3, %ymm3

    # Store to dst
    vmovupd %ymm3, (%rdi)

    # Increment k by 4
    addq    $4, %rcx
    jmp     .Lloop_k

.Lscalar_k:
    # Scalar fallback for remaining k (1,2,3 elements)
    # We'll do a simple scalar loop for k from current %rcx to %r9
    movq    %rcx, %rax
    leaq    (%r14,%rax,8), %rsi     # src + k*8 (but base is included in %rax? Wait)
    # Actually, we need base + k. Let's recompute address for each k.
    # Better: use the same base %rax (which is (i*n+j)*n) and add k.
    # We have %rax = base, %rcx = k.
    # Let's do a small loop.
    movq    %rcx, %rdx
.Lscalar_loop:
    cmpq    %r9, %rdx
    jg      .Lend_k

    # Compute index = base + k
    leaq    (%rax,%rdx), %rcx       # index
    leaq    (%r14,%rcx,8), %rsi     # src address
    leaq    (%r15,%rcx,8), %rdi     # dst address

    # Load center
    vmovsd  (%rsi), %xmm0
    # left
    vmovsd  -8(%rsi), %xmm1
    # right
    vmovsd  8(%rsi), %xmm2
    # down
    vmovsd  -(%rbp)(%rsi), %xmm3
    # up
    vmovsd  (%rbp)(%rsi), %xmm4
    # back
    vmovsd  -(%r8)(%rsi), %xmm5
    # front
    vmovsd  (%r8)(%rsi), %xmm6

    # D_k = left + right - 2*center
    vmulsd  %xmm14, %xmm0, %xmm7
    vaddsd  %xmm1, %xmm7, %xmm7
    vaddsd  %xmm2, %xmm7, %xmm7

    # D_j = down + up - 2*center
    vmulsd  %xmm14, %xmm0, %xmm8
    vaddsd  %xmm3, %xmm8, %xmm8
    vaddsd  %xmm4, %xmm8, %xmm8

    # D_i = back + front - 2*center
    vmulsd  %xmm14, %xmm0, %xmm9
    vaddsd  %xmm5, %xmm9, %xmm9
    vaddsd  %xmm6, %xmm9, %xmm9

    # Sum
    vaddsd  %xmm7, %xmm8, %xmm7
    vaddsd  %xmm9, %xmm7, %xmm7

    # *0.125
    vmulsd  %xmm15, %xmm7, %xmm7

    # +center
    vaddsd  %xmm0, %xmm7, %xmm7

    # Store
    vmovsd  %xmm7, (%rdi)

    incq    %rdx
    jmp     .Lscalar_loop

.Lend_k:
    incq    %r11        # j++
    jmp     .Lloop_j

.Lend_j:
    incq    %r10        # i++
    jmp     .Lloop_i

.Lend_i:
    # Swap src and dst for next tstep
    movq    %r14, %rax
    movq    %r15, %r14
    movq    %rax, %r15

    decq    %r12
    jne     .Ltsteps

.Lfinish:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.section .rodata
.align 8
.LCm2:
    .long 0x00000000
    .long 0xc0000000        # -2.0
.LC0125:
    .long 0x00000000
    .long 0x3fc00000        # 0.125

.size heat3d, .-heat3d

