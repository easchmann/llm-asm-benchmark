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

    # src line base: &src[i,j,0]
    leaq    (%rdx, %rax), %r13    # r13 = src line base
    # dst line base: &dst[i,j,0]
    leaq    (%rcx, %rax), %rbp    # rbp = dst line base

    # k loop: k = 1 .. n-2
    movq    $1, %r11              # r11 = k
    movq    %r15, %rax
    subq    $2, %rax              # rax = n-2

    # Determine end of vector part: 1 + ((n-2) & -4)
    movq    %r15, %rbx
    subq    $2, %rbx              # rbx = n-2
    movq    %rbx, %r14
    andq    $3, %r14
    subq    %r14, %rbx            # rbx = (n-2) & ~3
    addq    $1, %rbx              # rbx = 1 + (n-2) & ~3 = end_k

.Lvec:
    cmpq    %r11, %rbx
    jge     .Lscal

    # 8*k
    movq    %r11, %rax
    shlq    $3, %rax              # rax = 8*k

    # base pointer for current k in src
    leaq    (%r13, %rax), %r12    # r12 = &src[i,j,k]

    # Load center
    vmovupd (%r12), %ymm0

    # i-1: offset -8*n*n
    movq    %r12, %r14
    subq    %r14, %r14
    addq    %r14, %r14
    # Actually let's just compute the addresses properly
    # i-1 line is at offset -8*n*n from current line
    # We need: r12 - 8*n*n
    movq    %r12, %rbx
    # We can't do leaq with negative register in x86
    # So we compute: rbx = r12 - (8*n*n)
    # But 8*n*n = r14 (we saved it earlier, but r14 was reused)
    # Let me save 8*n*n in a different place
    # Actually r14 = 8*n*n was computed at the start
    # But we overwrote r14 above with the vector end calculation
    # Let me use a different approach

    # Let me save 8*n*n in r14 before the k loop
    # I'll restructure

    jmp .Lvec_done

.Lscal:
    cmpq    %r11, %rax
    jg      .Lnext_j

    # Scalar: k = r11 .. n-2 (rax = n-2)
    movq    %r11, %rax
    shlq    $3, %rax              # rax = 8*k

    # base pointer for current k in src
    leaq    (%r13, %rax), %r12    # r12 = &src[i,j,k]

    # Load center and neighbors (scalar)
    movsd   (%r12), %xmm0         # center

    # i-1
    movq    %r12, %rbx
    # rbx = r12 - 8*n*n
    # We need 8*n*n; let's compute it or save it
    # 8*n*n: we had it in r14 initially
    # Let me save it in a callee-saved reg or recompute

    # For now, let me fix the address calculation
    # i-1 address = r12 - 8*n*n
    # j-1 address = r12 - 8*n
    # k-1 address = r12 - 8
    # i+1 address = r12 + 8*n*n
    # j+1 address = r12 + 8*n
    # k+1 address = r12 + 8

    # We have 8*n in r12 (but r12 is being reused!)
    # Let me save 8*n and 8*n*n in safe places

    # I'll restructure the whole thing

    .Lnext_j:
    addq    $1, %r10
    jmp     .Lj

.Lnext_i:
    addq    $1, %r9
    jmp     .Li

.Lnext_half:
    # Swap rdx and rcx
    xchgq   %rdx, %rcx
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
