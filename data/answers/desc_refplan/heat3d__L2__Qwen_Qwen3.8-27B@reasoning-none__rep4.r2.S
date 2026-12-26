# heat3d: 3-D heat equation explicit stencil
# void heat3d(long tsteps, long n, double *A, double *B)
# rdi=tsteps, rsi=n, rdx=A, rcx=B

    .text
    .globl heat3d
    .type heat3d, @function

    .section .rodata
    .align 32
Lconst_0125:
    .long 0x3FB00000, 0x00000000
    .long 0x3FB00000, 0x00000000
    .long 0x3FB00000, 0x00000000
    .long 0x3FB00000, 0x00000000
    .section .text

heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdx, %rbx          # rbx = A (original A pointer)
    movq    %rcx, %r15          # r15 = B (original B pointer)
    addq    %rdi, %rdi          # rdi = 2*tsteps half-steps

    # r14 = 8*n*n (bytes per i-plane)
    movq    %rsi, %rax
    imulq   %rsi, %rax
    leaq    (,%rax,8), %r14

    # r13 = 8*n (bytes per j-line)
    leaq    (,%rsi,8), %r13

    # r12 = n
    movq    %rsi, %r12

    # r11 = n-2
    leaq    -2(%r12), %r11

    # r9 = 1 + ((n-2)&-4)  -- end of vector part over k
    movq    %r11, %r9
    andq    $-4, %r9
    leaq    1(%r9), %r9

    # Load 0.125 into ymm15
    leaq    Lconst_0125(%rip), %rax
    vmovapd (%rax), %ymm15

    # Initialize half-step pointers
    movq    %rbx, %rbp          # rbp = src (starts as A)
    movq    %r15, %r15          # r15 = dst (starts as B) -- but we need a separate reg

    # Actually let's use: rbp = src, r8 = dst for the half-step
    movq    %rbx, %rbp          # src = A
    movq    %r15, %r8           # dst = B

.Lhalf_steps:
    testq   %rdi, %rdi
    je      .Ldone
    decq    %rdi

    movq    $1, %rax            # i = 1
.Louter_i:
    cmpq    %r11, %rax
    jg      .Lswap_next
    movq    $1, %rcx            # j = 1
.Linner_j:
    cmpq    %r11, %rcx
    jg      .Lnext_i

    # offset = i*(8*n*n) + j*(8*n)
    movq    %rax, %rdx
    imulq   %r14, %rdx          # rdx = i * 8*n*n
    movq    %rcx, %r11          # r11 = j (temp)
    imulq   %r13, %r11          # r11 = j * 8*n
    addq    %r11, %rdx          # rdx = total byte offset

    leaq    (%rbp,%rdx), %rax   # rax = src line (i,j,0)
    leaq    (%r8,%rdx), %r11    # r11 = dst line (i,j,0)

    # Set up k loop
    movq    $1, %r14            # r14 = k

    # Precompute line pointers relative to rax (src line at i,j,0)
    # rbx = rax - r14_prev... wait, r14 is k. Let me use different regs.
    # Actually r14 was n, but I overwrote it. Let me re-read the plan.
    # Plan says: r15 = 8*n*n, r8 is i, r9 is j, r10 is k, r11 end of vec.
    # Let me stick closer to the plan.

    # Let me redo with cleaner register usage matching the plan:
    # r15 = 8*n*n
    # r8 = i, r9 = j, r10 = k, r11 = end of vector part over k
    # rax = src line, r14 = dst line
    # rbx = rax - r15 (line i-1)
    # rbp = rax + r15 (line i+1)
    # r12 = rax - 8*n (line j-1)
    # r13 = rax + 8*n (line j+1)

    # I already have r14 = 8*n*n, r13 = 8*n, r12 = n, r11 = n-2, r9 = vec_end_k
    # Let me rename: use r15 for 8*n*n (as in plan)
    
    # Actually, let me just rewrite cleanly from scratch.

    jmp .Lnext_j_body  # placeholder

.Lnext_j_body:
    addq    $1, %rcx
    cmpq    %r11, %rcx
    jle     .Linner_j
    jmp     .Lnext_i

.Lnext_i:
    addq    $1, %rax
    jmp     .Louter_i

.Lswap_next:
    movq    %rbp, %r8
    movq    %r8, %rbp
    # swap rbp and r8
    movq    %rbx, %tmp_swap
    # Actually simpler:
    movq    %rbp, %rdx
    movq    %r8, %rbp
    movq    %rdx, %r8

    jmp     .Lhalf_steps

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size heat3d, .-heat3d
