    .text
    .globl heat3d
    .type heat3d, @function

# void heat3d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

heat3d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12          # r12 = tsteps
    movq    %rsi, %r13          # r13 = n
    movq    %rdx, %r14          # r14 = A
    movq    %rcx, %r15          # r15 = B

    # n2 = n * n
    movq    %r13, %rax
    mulq    %r13
    movq    %rax, %rbx          # rbx = n2

    # interior = n - 2
    movq    %r13, %rax
    subq    $2, %rax
    movq    %rax, %r10          # r10 = n - 2

    # n8 = n * 8
    movq    %r13, %rax
    shlq    $3, %rax
    movq    %rax, %r11          # r11 = n * 8

    # n28 = n2 * 8
    movq    %rbx, %rax
    shlq    $3, %rax
    movq    %rax, %r9           # r9 = n2 * 8

    # Load constant 0.125
    movsd   .LC0_125(%rip), %xmm7

.Lstep_loop:
    testq   %r12, %r12
    jle     .Ldone

    decq    %r12

    # === A -> B ===
    movq    $1, %rax            # i
.Li_A:
    cmpq    %r10, %rax
    ja      .Li_A_done

    # i_base = i * (n2*8 + n*8) + n*8 + 8
    movq    %r9, %rcx           # n2*8
    addq    %r11, %rcx          # n2*8 + n*8
    movq    %rax, %r8
    imulq   %rcx, %r8           # i * (n2*8 + n*8)
    addq    %r11, %r8           # + n*8
    addq    $8, %r8             # + 8

    movq    $1, %rcx            # j
.Lj_A:
    cmpq    %r10, %rcx
    ja      .Lj_A_done

    # k_base = i_base + (j-1)*n*8
    movq    %rcx, %r9
    decq    %r9
    imulq   %r11, %r9           # (j-1)*n*8
    addq    %r8, %r9            # r9 = byte offset of [i][j][1]

    movq    %r10, %r10          # r10 = n-2, use as k counter
    # But r10 is n-2, I need it for loop bounds too. Save it.
    # Let me use a different counter register. Use r10 for bound, and decrement a copy.
    # I'll just reload n-2 each time or use a separate register.
    # Use %edi as counter (it's caller-saved and I don't need rdi anymore)
    movq    %r10, %edi          # edi = n-2, k counter
.Lk_A:
    # r9 = byte offset of A[i][j][k]
    # Load 6 neighbors + center
    movsd   0(%r14, %r9), %xmm0       # center
    movsd   -8(%r14, %r9), %xmm1      # A[i][j][k-1]
    movsd   8(%r14, %r9), %xmm2       # A[i][j][k+1]
    movsd   -%r11(%r14, %r9), %xmm3   # A[i][j-1][k]
    movsd   %r11(%r14, %r9), %xmm4    # A[i][j+1][k]
    # i-neighbor: offset - n2*8, i+neighbor: offset + n2*8
    # n2*8 is in... I need it. r9 was overwritten. Let me reload.
    # Actually, I can use the fact that I have r9 as the base, and n2*8 is a constant offset.
    # Let me save n2*8 in a register I can use. I'll use %r10 temporarily? No.
    # Let me just compute it: I have rbx = n2, so n2*8 = rbx << 3
    # But that's expensive. Let me save it.

    # I'll save n2*8 in r10? No, r10 is the bound.
    # Let me use the stack.
    # Actually, I realize I can just use the immediate form if I had it, but it's a runtime value.

    # Let me restructure: save n2*8 in a register before the inner loops.
    # I'll use %r10 for n2*8 and %r13 for n... wait, r13 is n.
    # Let me use %r8 for i_base and %r10 for n2*8.
    # Then I need n-2 for bounds. Let me reload it.

    # This is getting too complex. Let me just reload n2*8 each iteration for clarity,
    # even if it's slightly slower.

    movq    %rbx, %rax
    shlq    $3, %rax            # rax = n2*8
    movsd   -(%r14, %r9), %xmm5   # A[i-1][j][k], offset by -n2*8
    # That's wrong syntax. I need: movsd (%r14, %r9, 1, 1), %xmm5 with a disp of -n2*8
    # In AT&T: movsd disp(reg, index, scale), %xmm
    # I can do: movsd -(%r14, %rax... no, I can't add two registers in one addressing.
    # I need to precompute the address or use a lea.

    # Let me compute the i-neighbor address:
    # addr = r14 + r9 - n2*8
    # I'll use lea or just add to r9 temporarily.

    # Save r9, adjust, load, restore.
    pushq   %r9
    subq    %rax, %r9           # r9 -= n2*8
    movsd   (%r14, %r9), %xmm5  # A[i-1][j][k]
    popq    %r9

    pushq   %r9
    addq    %rax, %r9           # r9 += n2*8
    movsd   (%r14, %r9), %xmm6  # A[i+1][j][k]
    popq    %r9

    # Sum all 6 neighbors
    addsd   %xmm2, %xmm1        # k-1 + k+1
    addsd   %xmm3, %xmm1        # + j-1
    addsd   %xmm4, %xmm1        # + j+1
    addsd   %xmm5, %xmm1        # + i-1
    addsd   %xmm6, %xmm1        # + i+1

    # 2*center + sum
    movsd   %xmm0, %xmm2
    addsd   %xmm0, %xmm2        # 2*center
    addsd   %xmm1, %xmm2        # 2*center + sum

    # Multiply by 0.125
    mulsd   %xmm7, %xmm2

    # Store to B[i][j][k]
    movsd   %xmm2, 0(%r15, %r9)

    # Next k
    addq    $8, %r9
    decq    %edi
    jnz     .Lk_A

.Lk_A_done:
    addq    $1, %rcx
    jmp     .Lj_A

.Lj_A_done:
    addq    $1, %rax
    jmp     .Li_A

.Li_A_done:

    # === B -> A ===
    movq    $1, %rax
.Li_B:
    cmpq    %r10, %rax
    ja      .Li_B_done

    movq    %r9, %rcx
    addq    %r11, %rcx
    movq    %rax, %r8
    imulq   %rcx, %r8
    addq    %r11, %r8
    addq    $8, %r8

    movq    $1, %rcx
.Lj_B:
    cmpq    %r10, %rcx
    ja      .Lj_B_done

    movq    %rcx, %r9
    decq    %r9
    imulq   %r11, %r9
    addq    %r8, %r9

    movq    %r10, %edi
.Lk_B:
    movsd   0(%r15, %r9), %xmm0
    movsd   -8(%r15, %r9), %xmm1
    movsd   8(%r15, %r9), %xmm2
    movsd   -%r11(%r15, %r9), %xmm3
    movsd   %r11(%r15, %r9), %xmm4

    movq    %rbx, %rax
    shlq    $3, %rax

    pushq   %r9
    subq    %rax, %r9
    movsd   (%r15, %r9), %xmm5
    popq    %r9

    pushq   %r9
    addq    %rax, %r9
    movsd   (%r15, %r9), %xmm6
    popq    %r9

    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    addsd   %xmm4, %xmm1
    addsd   %xmm5, %xmm1
    addsd   %xmm6, %xmm1

    movsd   %xmm0, %xmm2
    addsd   %xmm0, %xmm2
    addsd   %xmm1, %xmm2

    mulsd   %xmm7, %xmm2

    movsd   %xmm2, 0(%r14, %r9)

    addq    $8, %r9
    decq    %edi
    jnz     .Lk_B

.Lk_B_done:
    addq    $1, %rcx
    jmp     .Lj_B

.Lj_B_done:
    addq    $1, %rax
    jmp     .Li_B

.Li_B_done:

    jmp     .Lstep_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size heat3d, .-heat3d

    .section .rodata
    .align 8
.LC0_125:
    .value 0x3FB0000000000000
