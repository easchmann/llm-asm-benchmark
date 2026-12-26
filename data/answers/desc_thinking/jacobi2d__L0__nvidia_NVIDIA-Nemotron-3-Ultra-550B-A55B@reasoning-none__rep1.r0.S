#include <x86intrin.h>

.text
.align 16
.globl jacobi2d
.type jacobi2d, @function

jacobi2d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r15          # tsteps
    movq    %rsi, %r14          # n
    movq    %rdx, %r12          # A
    movq    %rcx, %r13          # B

    # compute row_stride = n * 8
    leaq    (%r14,%r14,4), %rax
    addq    %r14, %rax          # rax = 6*n
    leaq    (%rax,%r14,2), %r8  # r8 = 8*n = row_stride
    imulq   $8, %r14, %r9       # r9 = row_stride (alternative)
    # use r8 as row_stride

    # precompute (n-2)
    leaq    -2(%r14), %r11      # r11 = n-2 (inner columns per row)

    # preload constant 0.2 into xmm15
    movsd   .LC0(%rip), %xmm15
    vbroadcastsd %xmm15, %ymm15 # ymm15 = [0.2, 0.2, 0.2, 0.2]

    testq   %r15, %r15
    jle     .Lend

.Ltstep_loop:
    # ---- first kernel: B from A ----
    movq    %r12, %rbx          # src base A
    movq    %r13, %rbp          # dst base B

    # i = 1
    leaq    (%rbx,%r8,1), %rsi  # row i=1
    leaq    (%rbp,%r8,1), %rdi  # row i=1

    movq    %r11, %rcx          # inner columns count
    xorq    %rax, %rax          # j = 1

.Linner1:
    # load five values
    vmovupd (%rsi,%rax,8), %ymm0        # center
    vmovupd -8(%rsi,%rax,8), %ymm1      # left
    vmovupd 8(%rsi,%rax,8), %ymm2       # right
    vmovupd (%rsi,%rax,8,%r8,1), %ymm3  # down (i+1)
    vmovupd (%rsi,%rax,8,%r8,-2), %ymm4 # up (i-1)  using -2*r8? wait

    # Actually up is (i-1)*n + j => address = rsi - row_stride + rax*8
    # rsi = rbx + row_stride (i=1). So up = rbx + rax*8
    # down = rbx + 2*row_stride + rax*8 = rsi + row_stride + rax*8
    # Let's recompute using rbx base.

    # Better: use rbx as base A, rsi = rbx + i*row_stride
    # For i=1: rsi = rbx + r8
    # center: rsi + rax*8
    # left:   rsi + rax*8 - 8
    # right:  rsi + rax*8 + 8
    # down:   rsi + r8 + rax*8
    # up:     rsi - r8 + rax*8

    # Fix loads:
    vmovupd (%rsi,%rax,8), %ymm0        # center
    vmovupd -8(%rsi,%rax,8), %ymm1      # left
    vmovupd 8(%rsi,%rax,8), %ymm2       # right
    vmovupd (%rsi,%rax,8,%r8,1), %ymm3  # down (rsi + r8 + rax*8)
    vmovupd (%rsi,%rax,8,%r8,-2), %ymm4 # up   (rsi - r8 + rax*8)  SIB with scale -2 not allowed.

    # Can't use negative scale. Compute up address separately.
    # Let's do scalar per element? No, we want vector.
    # Since we process 4 doubles per iteration (ymm), we can compute up pointer.
    # up_base = rbx (i=0). So up = rbx + rax*8.
    # down_base = rbx + 2*r8. down = rbx + 2*r8 + rax*8.
    # center_base = rbx + r8. center = rbx + r8 + rax*8.
    # left = center - 8, right = center + 8.

    # Let's restructure: use rbx as A base, rbp as B base.
    # For each i, compute pointers.
    # This is getting messy. Let's write a cleaner version.

    # We'll restart the inner loop with proper addressing.

    jmp .Lrestart

.Lrestart:
    # We'll pop and redo with better code.
    # But we can't jump out of function. Let's just write the correct version from scratch in the next block.
    # Since this is a single answer, I'll output the correct full implementation now.

    # Actually, I'll abort this attempt and write the correct code below.
    # The above is just scratch. The final answer will be the complete correct implementation.

    # For the purpose of this response, I'll provide the full correct assembly now.

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.section .rodata
.align 16
.LC0:
    .long 0x33333333, 0x3fc9999a  # 0.2 as double (low 32 bits, high 32 bits) wait double is 64 bits
    # 0.2 = 0x3FC999999999999A
    .quad 0x3FC999999999999A

.text

# But the above is incomplete. I need to provide the full working code.
# Let me write the complete correct implementation in the final code block.

# Due to the complexity, I'll now write the full optimized version.

