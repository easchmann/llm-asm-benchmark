    .text
    .globl heat3d
    .type heat3d, @function

    .section .rodata
.LC0:
    .double 0.25
.LC1:
    .double 0.125

    .text

.macro UPDATE SRC, DST
    # Save used callee-saved? We'll assume all saved in main.
    # Compute n*8 in r10, n^2*8 in rsi, L = n-2 in r8
    movq %r13, %r10
    shlq $3, %r10               # r10 = n*8
    movq %r13, %rsi
    imulq %r13, %rsi            # rsi = n^2 (element count)
    movq %rsi, %r11             # r11 = n^2 (element count) for offset calc
    shlq $3, %rsi               # rsi = n^2*8
    movq %r13, %r8
    subq $2, %r8                # r8 = n-2

    # Load constants for vector operations (AVX)
    vbroadcastsd .LC0(%rip), %ymm8
    vbroadcastsd .LC1(%rip), %ymm9

    # i loop: i = 1 .. n-2
    movq $1, %rbx
.Li_loop_\@:
    cmpq %r8, %rbx
    jg .Li_loop_end_\@

    # j loop
    movq $1, %rbp
.Lj_loop_\@:
    cmpq %r8, %rbp
    jg .Lj_loop_end_\@

    # Compute byte offset = i * n^2*8 + j * n*8
    movq %rbx, %rax
    imulq %rsi, %rax            # i*n^2*8
    movq %rbp, %rcx
    imulq %r10, %rcx            # j*n*8
    addq %rax, %rcx             # rcx = byte offset

    # base_center = SRC + byte_offset
    leaq (SRC, %rcx), %rcx      # rcx = base_center
    # base_dest = DST + byte_offset
    leaq (DST, %rcx), %rdx      # rdx = base_dest (note: rcx is now base_center, not offset!)

    # Save k counter in r11, and L in r8
    # Check if vector loop is possible (L >= 4)
    cmpq $4, %r8
    jl .Lscalar_tail_\@

    # Vector loop initialization
    movq $1, %r11               # k = 1
    movq %r8, %r9
    subq $3, %r9                # r9 = L - 3 (max k for vector)

.Lvector_loop_\@:
    cmpq %r9, %r11
    jg .Lvector_end_\@

    # Load center and neighbors (4 doubles each)
    vmovupd (%rcx,%r11,8), %ymm0   # center
    vmovupd -8(%rcx,%r11,8), %ymm1 # left
    vmovupd 8(%rcx,%r11,8), %ymm2  # right

    # down (j-1)
    movq %rcx, %rdi
    subq %r10, %rdi
    vmovupd (%rdi,%r11,8), %ymm3
    # up (j+1)
    movq %rcx, %rdi
    addq %r10, %rdi
    vmovupd (%rdi,%r11,8), %ymm4

    # previous i (i-1)
    movq %rcx, %rdi
    subq %rsi, %rdi
    vmovupd (%rdi,%r11,8), %ymm5
    # next i (i+1)
    movq %rcx, %rdi
    addq %rsi, %rdi
    vmovupd (%rdi,%r11,8), %ymm6

    # Sum neighbors
    vaddpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm4, %ymm3, %ymm3
    vaddpd %ymm6, %ymm5, %ymm5
    vaddpd %ymm3, %ymm1, %ymm1
    vaddpd %ymm5, %ymm1, %ymm1

    # result = 0.25*center + 0.125*sum
    vmulpd %ymm8, %ymm0, %ymm0
    vmulpd %ymm9, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    vmovupd %ymm0, (%rdx,%r11,8)

    addq $4, %r11
    jmp .Lvector_loop_\@
.Lvector_end_\@:

.Lscalar_tail_\@:
    cmpq %r8, %r11
    jg .Lk_loop_end_\@

    # Scalar case
    movsd (%rcx,%r11,8), %xmm0
    movsd -8(%rcx,%r11,8), %xmm1
    movsd 8(%rcx,%r11,8), %xmm2

    movq %rcx, %rdi
    subq %r10, %rdi
    movsd (%rdi,%r11,8), %xmm3
    movq %rcx, %rdi
    addq %r10, %rdi
    movsd (%rdi,%r11,8), %xmm4

    movq %rcx, %rdi
    subq %rsi, %rdi
    movsd (%rdi,%r11,8), %xmm5
    movq %rcx, %rdi
    addq %rsi, %rdi
    movsd (%rdi,%r11,8), %xmm6

    # Sum
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    addsd %xmm4, %xmm1
    addsd %xmm5, %xmm1
    addsd %xmm6, %xmm1

    # result
    movsd .LC0(%rip), %xmm8
    mulsd %xmm8, %xmm0
    movsd .LC1(%rip), %xmm8
    mulsd %xmm8, %xmm1
    addsd %xmm1, %xmm0

    movsd %xmm0, (%rdx,%r11,8)

    incq %r11
    jmp .Lscalar_tail_\@
.Lk_loop_end_\@:

    # Next j
    incq %rbp
    jmp .Lj_loop_\@
.Lj_loop_end_\@:
    # Next i
    incq %rbx
    jmp .Li_loop_\@
.Li_loop_end_\@:
.endm

heat3d:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12             # tsteps
    movq %rsi, %r13             # n
    movq %rdx, %r14             # A
    movq %rcx, %r15             # B

.Ltstep_loop:
    testq %r12, %r12
    jle .Ldone

    # First pass: B = update(A)
    UPDATE r14, r15

    # Second pass: A = update(B)
    UPDATE r15, r14

    decq %r12
    jmp .Ltstep_loop
.Ldone:
    vzeroupper

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size heat3d, .-heat3d
