.text
.globl heat3d
.type heat3d, @function

.section .rodata
.align 32
.Lcoef125:
    .quad 0x3F30000000000000   # 0.125 as double
    .quad 0x3F30000000000000
    .quad 0x3F30000000000000
    .quad 0x3F30000000000000

.text
heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
    # Convert to half-steps
    leaq    (%rdi, %rdi), %rdi
    testq   %rdi, %rdi
    jle     .Ldone

    # r15 = 8 * n * n
    movq    %rsi, %r15
    imulq   %rsi, %r15
    leaq    (%r15, %r15, 7), %r15   # r15 * 8

    # r11 = 1 + ((n-2) & -4)
    movq    %rsi, %rax
    leaq    -2(%rax), %rax
    andq    $-4, %rax
    leaq    1(%rax), %r11

    # 8*n
    movq    %rsi, %r12
    shlq    $3, %r12

    # Broadcast 0.125 to ymm15
    vmovapd .Lcoef125(%rip), %ymm15

.Lhstep:
    # i from 1 to n-2
    movq    $1, %r8
.Li_loop:
    # j from 1 to n-2
    movq    $1, %r9
.Lj_loop:
    # Compute byte offset for line (i, j, 0): off = 8 * ((i*n + j) * n)
    movq    %rsi, %rax
    imulq   %r8, %rax
    addq    %r9, %rax
    imulq   %rsi, %rax
    leaq    (%rax, %rax, 7), %rax   # rax = 8 * ((i*n+j)*n)

    # Source line base: src + offset
    leaq    (%rdx, %rax, 1), %r14   # r14 = src(i,j,0)
    # Dest line base: dst + offset
    leaq    (%rcx, %rax, 1), %r13   # r13 = dst(i,j,0)

    # Line i-1: r14 - r15
    movq    %r14, %rbx
    subq    %r15, %rbx
    # Line i+1: r14 + r15
    movq    %r14, %rbp
    addq    %r15, %rbp
    # Line j-1: r14 - 8*n
    movq    %r14, %r10
    subq    %r12, %r10
    # Line j+1: r14 + 8*n
    movq    %r14, %r11
    addq    %r12, %r11

    # Vector loop over k from 1, step 4, while k < r11
    movq    $1, %r10
.Lvec_loop:
    cmpl    %r11d, %r10d
    jge     .Lscalar_loop

    # k is in %r10, offset = 8*k
    movq    %r10, %rax
    shlq    $3, %rax

    # Load six vectors of 4 doubles
    vmovupd (%rbp, %rax, 1), %ymm0   # i+1
    vmovupd (%rbx, %rax, 1), %ymm1   # i-1
    vmovupd (%r11, %rax, 1), %ymm2   # j+1
    vmovupd (%r10, %rax, 1), %ymm3   # j-1  -- wait, r10 is k here!

    # Oops, I used r10 for both the loop counter and j-1 line pointer.
    # Let me fix register allocation.

    # Actually, in the plan, r10 is k. Let me use r12 for j-1 and r13 for j+1,
    # but r13 is already used for dest. Let me re-plan registers for the inner loop.

    # I'll use:
    #   rbx = line i-1
    #   rbp = line i+1
    #   r12 = line j-1
    #   r13 = line j+1  -- conflict with dest
    # Let me save dest to a different register.

    # Let me restart with cleaner register allocation.

.Linner_restart:
    .

# Complete rewrite with proper registers:
# Callee-saved: rbx, rbp, r12, r13, r14, r15
# r15 = 8*n*n, r14 = dest line, rbx = line i-1, rbp = line i+1
# r12 = line j-1, r13 = line j+1
# r8 = i, r9 = j, r10 = k, r11 = vec_end
# rax, rcx, rdx, rsi, rdi, rdi are free (rdi = half-steps counter)

.size heat3d, .-heat3d
