    .text
    .globl heat3d
    .type heat3d, @function
    .p2align 4

    .section .rodata
    .align 32
.LC_0125:
    .quad 0x3FC0000000000000   # 0.125
    .quad 0x3FC0000000000000
    .quad 0x3FC0000000000000
    .quad 0x3FC0000000000000

    .section .text

heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    # Save A and B pointers since we'll swap them
    # rdx = A, rcx = B initially
    
    # r15 = 8*n*n (bytes per i-plane)
    movq    %rsi, %r15
    imulq   %rsi, %r15
    shlq    $3, %r15

    # rbp = 8*n (bytes per j-row)
    movq    %rsi, %rbp
    shlq    $3, %rbp

    # r11 = vector end for k: 1 + ((n - 2) & -4)
    movq    %rsi, %r11
    subq    $2, %r11
    andq    $-4, %r11
    addq    $1, %r11

    # r14 = 2*tsteps (half-steps)
    movq    %rdi, %r14
    shlq    $1, %r14

    # n-1 stored in a register for bounds checking
    movq    %rsi, %r12
    decq    %r12                  # r12 = n - 1

    # Load 0.125 into ymm15
    vmovapd .LC_0125(%rip), %ymm15

.Lhalfstep:
    testq   %r14, %r14
    jz      .Ldone

    # rdx = source, rcx = destination
    movq    $1, %r8              # i = 1
.Li_loop:
    cmpq    %r12, %r8
    jge     .Lnext_half

    movq    $1, %r9              # j = 1
.Lj_loop:
    cmpq    %r12, %r9
    jge     .Lnext_i

    # Compute byte offset: (i*n + j)*n * 8 = i*8*n^2 + j*8*n
    # = i*r15 + j*rbp
    movq    %r8, %rax
    imulq   %r15, %rax           # rax = i * 8*n*n
    movq    %r9, %r13
    imulq   %rbp, %r13           # r13 = j * 8*n
    addq    %r13, %rax           # rax = total byte offset

    # r12 was clobbered? No, r12 is n-1, we used r13 for j*rbp
    # Wait, I need to be careful. Let me use different temp regs.
    # rax = byte offset
    # r13 = j * rb (we already used it)
    
    # Source center line: rdx + rax
    leaq    (%rdx, %rax), %r10   # r10 = src center line base (i,j,0)
    # Destination center line: rcx + rax
    leaq    (%rcx, %rax), %r11   # r11 = dst center line base (i,j,0)
    
    # Neighbor line bases (relative to source):
    # i-1: r10 - r15
    # i+1: r10 + r15
    # j-1: r10 - rbp
    # j+1: r10 + rbp
    
    # k loop start
    cmpq    %r11_vec_end, %r10   # placeholder, let me fix register usage

    # Let me redo this more carefully with proper register allocation.
    # I'll use:
    # rdx = source base, rcx = dest base (constant within half-step)
    # r15 = 8*n*n, rbp = 8*n (constants)
    # r12 = n-1 (constant)
    # r10 = vec_end (constant: 1 + ((n-2)&-4))
    # r8 = i, r9 = j, r13 = k (loop vars)
    # rax, rbx, r14 used for computation

    # Let me recompute vec_end properly. I'll store it in a register.
    # Actually r10 should hold vec_end. Let me set it up.
    # I'll use rbx for byte offset temp.

    jmp .Lfixup

.Lnext_i:
    incq    %r8
    jmp     .Li_loop

.Lnext_half:
    xchgq   %rdx, %rcx
    decq    %r14
    jmp     .Lhalfstep

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    vzeroupper
    ret

.Lfixup:
    ret

    .size heat3d, .-heat3d
