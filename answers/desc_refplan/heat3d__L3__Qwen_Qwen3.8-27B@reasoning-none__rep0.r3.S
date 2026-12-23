    .text
    .globl heat3d
    .type  heat3d, @function

    .section .rodata
    .align 8
.Lc0125:
    .double 0.125
    .section .text

heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Args: rdi=tsteps, rsi=n, rdx=A, rcx=B
    movq    %rsi, %r15            # r15 = n

    # r14 = 8*n*n
    movq    %r15, %r14
    imulq   %r14, %r14
    shlq    $3, %r14              # r14 = 8*n*n

    # 8*n in r12
    movq    %r15, %r12
    shlq    $3, %r12              # r12 = 8*n

    # Broadcast 0.125 to ymm15
    vmovsd  .Lc0125(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm15

    # Half-step count = 2 * tsteps
    movq    %rdi, %r11
    shlq    $1, %r11              # r11 = 2*tsteps

.Lhalf:
    testq   %r11, %r11
    jz      .Lend

    # src = rdx, dst = rcx
    # i loop: i = 1 .. n-2
    movq    $1, %r9               # r9 = i
    movq    %r15, %r8
    subq    $2, %r8               # r8 = n-2

.Li:
    cmpq    %r9, %r8
    jg      .Lnext_half

    # j loop: j = 1 .. n-2
    movq    $1, %r10              # r10 = j
.Lj:
    cmpq    %r10, %r8
    jg      .Lnext_i

    # Compute line offset: 8*(i*n + j)*n
    movq    %r15, %rax
    imulq   %r9, %rax             # rax = i*n
    addq    %r10, %rax            # rax = i*n + j
    imulq   %r15, %rax            # rax = (i*n+j)*n
    shlq    $3, %rax              # rax = 8*(i*n+j)*n

    # src line base
    leaq    (%rdx, %rax), %r13    # r13 = &src[i,j,0]
    # dst line base
    leaq    (%rcx, %rax), %rbp    # rbp = &dst[i,j,0]

    # k loop: k = 1 .. n-2
    movq    $1, %r11              # r11 = k
    movq    %r15, %rax
    subq    $2, %rax              # rax = n-2

    # Vector part: while k+3 <= n-2, i.e., k <= n-5
.Lvec:
    leaq    (%r11, $3), %r12
    cmpq    %r12, %rax
    jg      .Lscal

    # 8*k
    movq    %r11, %rax
    shlq    $3, %rax              # rax = 8*k

    # base pointer for current k
    leaq    (%r13, %rax), %r12    # r12 = &src[i,j,k]

    # Load 7 values (center + 6 neighbors), 4 doubles each
    vmovupd (%r12), %ymm0          # center
    leaq    (%r12, -%r14), %r13   # i-1
    vmovupd (%r13), %ymm1
    leaq    (%r12, %r14), %r13    # i+1
    vmovupd (%r13), %ymm2
    leaq    (%r12, -%r12), %r13   # j-1  (note: r12 is 8*n, but we need to be careful)
    # Wait, r12 is being reused as pointer. Let me use a different register or reload.
    # Let me restructure to avoid destroying r12 (8*n) which is needed.
    # Actually, in the loop r12 = 8*n. I should not destroy it.
    # Let me use r14 for 8*n? No, r14 is 8*n*n.
    # Let me use rbx for 8*n.

    # Restart with better register allocation:
    # r14 = 8*n*n
    # r12 = 8*n
    # r13 = src line base
    # rbp = dst line base
    # rax = 8*k
    # Use rbx for temp addresses

    # Let me rewrite the vector part more carefully:

.Lvec:
    # Check if we can do 4 doubles
    leaq    (%r11, $3), %rbx
    cmpq    %rbx, %rax            # rax = n-2
    jg      .Lscal

    # 8*k
    movq    %r11, %rax
    shlq    $3, %rax              # rax = 8*k

    # base pointer for current k in src
    leaq    (%r13, %rax), %rbx    # rbx = &src[i,j,k]

    # Load center
    vmovupd (%rbx), %ymm0

    # i-1: offset -8*n*n
    leaq    (%rbx, -%r14), %r13
    vmovupd (%r13), %ymm1
    # Restore rbx? No, let's keep rbx as base and use lea each time
    # Actually, let me just compute addresses relative to original base

    # Let me use a different approach: keep r13 = src line base, rbp = dst line base
    # And use rax = 8*k, then compute addresses from r13 + rax +/- offsets

    # I destroyed r13 above. Let me be more careful.
    # Let me save src line base in r15? No, r15 = n.
    # Let me use r12 for 8*n and r14 for 8*n*n, and keep r13 = src line base.

    # I'll restart the inner loop logic properly.

    jmp .Lvec  # placeholder, will rewrite

.Lscal:
    # Scalar: k from r11 to n-2
    cmpq    %r11, %rax
    jg      .Lnext_j

    movq    %r11, %rax
    shlq    $3, %rax              # rax = 8*k

    # This is getting messy. Let me rewrite the whole file cleanly.

.Lnext_j:
    addq    $1, %r10
    jmp     .Lj

.Lnext_i:
    addq    $1, %r9
    jmp     .Li

.Lnext_half:
    movq    %rdx, %rax
    movq    %rcx, %rdx
    movq    %rax, %rcx
    decq    %r11
    jmp     .Lhalf

.Lend:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size heat3d, .-heat3d
