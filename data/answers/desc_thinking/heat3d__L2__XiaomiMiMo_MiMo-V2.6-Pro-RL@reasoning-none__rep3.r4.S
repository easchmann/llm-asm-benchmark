    .section .rodata
    .align 32
.Lc0125:
    .double 0.125, 0.125, 0.125, 0.125

    .text
    .globl heat3d
    .type heat3d, @function
heat3d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rsi, %rbp          # rbp = n
    cmpq    $3, %rsi
    jl      .Ldone
    testq   %rdi, %rdi
    jle     .Ldone

    movq    %rdi, %r15          # r15 = tsteps loop counter

    # rbp = n
    # r9 = n*n
    movq    %rbp, %rax
    imulq   %rbp, %rax
    movq    %rax, %r9           # r9 = n*n

    movq    %rbp, %r8
    shlq    $3, %r8             # r8 = n*8 (bytes, j-neighbor offset)
    movq    %r9, %r10
    shlq    $3, %r10            # r10 = n*n*8 (bytes, k-neighbor offset)

    movq    %rbp, %r13
    subq    $2, %r13            # r13 = n-2 (max index)

.Ltsteps_loop:
    # k from 1..n-2
    movq    $1, %r14            # r14 = k

.Lk_loop:
    movq    $1, %r12            # r12 = j

.Lj_loop:
    # base_row_idx = (k*n + j)*n   (i=0 index)
    movq    %r14, %rax
    imulq   %rbp, %rax          # k*n
    addq    %r12, %rax          # k*n + j
    imulq   %rbp, %rax          # (k*n + j)*n
    # index of i=0 for this row

    # Pointers: A_base = A + rax*8, B_base = B + rax*8
    leaq    (%rdx, %rax, 8), %r11   # r11 = &A[k,j,0]
    leaq    (%rcx, %rax, 8), %rbx   # rbx = &B[k,j,0]

    movq    $1, %r9             # r9 = i (loop)

.Li_loop:
    movq    %r13, %rax
    subq    %r9, %rax           # rax = (n-2) - i
    cmpq    $3, %rax
    jl      .Li_tail_scalar

    # Vector path, process i..i+3
    leaq    (%r11, %r9, 8), %rax    # rax = &A[k,j,i]
    vmovupd (%rax), %ymm0           # center A[i..i+3]

    leaq    -8(%rax), %r8x          # invalid register name, use rsi? Use rcx?
    # We'll avoid: use rsi as temp? But rsi used; save/restore.
    # Instead use stack spill for temp or use unused register like C++ unused.
    # Let's use %rsi is not used since rbx held B original... wait rcx holds B after original.
    # Original: rdx=A, rcx=B; we have not changed these. So rcx still holds B (base pointer for this whole function call).
    # We can use RSI as scratch freely.

    leaq    -8(%rax), %rsi
    vmovupd (%rsi), %ymm1           # A[i-1..i+2]
    leaq    8(%rax), %rsi
    vmovupd (%rsi), %ymm2           # A[i+1..i+4]

    movq    %rax, %rsi
    subq    %r8, %rsi           # r8 = j-neighbor offset (n*8)
    vmovupd (%rsi), %ymm3           # A[k,j-1,i..i+3]
    movq    %rax, %rsi
    addq    %r8, %rsi
    vmovupd (%rsi), %ymm4           # A[k,j+1,i..i+3]
    movq    %rax, %rsi
    subq    %r10, %rsi          # r10 = k-neighbor offset (n*n*8)
    vmovupd (%rsi), %ymm5           # A[k-1,j,i..i+3]
    movq    %rax, %rsi
    addq    %r10, %rsi
    vmovupd (%rsi), %ymm6           # A[k+1,j,i..i+3]

    # Sum of 6 neighbors
    vaddpd  %ymm1, %ymm2, %ymm7
    vaddpd  %ymm3, %ymm4, %ymm8
    vaddpd  %ymm5, %ymm6, %ymm9
    vaddpd  %ymm7, %ymm8, %ymm7
    vaddpd  %ymm7, %ymm9, %ymm7     # ymm7 = sum of 6 neighbors

    # 6 * center
    vaddpd  %ymm0, %ymm0, %ymm8     # 2x
    vaddpd  %ymm8, %ymm8, %ymm9     # 4x
    vaddpd  %ymm8, %ymm9, %ymm8     # 6x

    vsubpd  %ymm8, %ymm7, %ymm7     # Di+Dj+Dk

    # *0.125
    vmovapd .Lc0125(%rip), %ymm10
    vmulpd  %ymm10, %ymm7, %ymm7

    vaddpd  %ymm0, %ymm7, %ymm7     # result

    # Store to B
    leaq    (%rbx, %r9, 8), %rsi
    vmovupd %ymm7, (%rsi)

    addq    $4, %r9
    jmp     .Li_loop

.Li_tail_scalar:
    cmpq    %r13, %r9
    jg      .Li_done

.Li_scalar_loop:
    leaq    (%r11, %r9, 8), %rax    # rax = &A[k,j,i]
    movsd   (%rax), %xmm0           # center

    movsd   -8(%rax), %xmm1
    movsd   8(%rax), %xmm2
    movq    %rax, %rsi
    subq    %r8, %rsi
    movsd   (%rsi), %xmm3           # j-1
    movq    %rax, %rsi
    addq    %r8, %rsi
    movsd   (%rsi), %xmm4           # j+1
    movq    %rax, %rsi
    subq    %r10, %rsi
    movsd   (%rsi), %xmm5           # k-1
    movq    %rax, %rsi
    addq    %r10, %rsi
    movsd   (%rsi), %xmm6           # k+1

    addsd   %xmm1, %xmm2            # i-1 + i+1
    addsd   %xmm3, %xmm4
    addsd   %xmm5, %xmm6
    addsd   %xmm2, %xmm4
    addsd   %xmm6, %xmm4            # sum of 6 neighbors

    movapd  %xmm0, %xmm7            # center
    addsd   %xmm7, %xmm7            # 2x
    movapd  %xmm7, %xmm8
    addsd   %xmm8, %xmm8            # 4x
    addsd   %xmm7, %xmm8            # 6x

    subsd   %xmm8, %xmm4            # Di+Dj+Dk

    # *0.125
    mulsd   .Lc0125(%rip), %xmm4

    addsd   %xmm0, %xmm4            # result = center + 0.125*t

    leaq    (%rbx, %r9, 8), %rsi
    movsd   %xmm4, (%rsi)

    incq    %r9
    cmpq    %r13, %r9
    jle     .Li_scalar_loop

.Li_done:
    incq    %r12            # j++
    cmpq    %r13, %r12
    jle     .Lj_loop

    incq    %r14            # k++
    cmpq    %r13, %r14
    jle     .Lk_loop

    # Swap A and B
    movq    %rdx, %rsi
    movq    %rcx, %rdx
    movq    %rsi, %rcx

    decq    %r15
    jnz     .Ltsteps_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size heat3d, .-heat3d
