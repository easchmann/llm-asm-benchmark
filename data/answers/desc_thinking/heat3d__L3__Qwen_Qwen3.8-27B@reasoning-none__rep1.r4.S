    .text
    .globl heat3d
    .p2align 4

# void heat3d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load arguments
    movq    %rdi, %r10      # r10 = tsteps (remaining)
    movq    %rsi, %r11      # r11 = n
    movq    %rdx, %r12      # r12 = base of A
    movq    %rcx, %r13      # r13 = base of B

    # Precompute strides in bytes
    # i_stride = n*n*8
    # j_stride = n*8

    movq    %r11, %rax
    mulq    %rax             # rax = n*n
    salq    $3, %rax         # rax = n*n*8
    movq    %rax, %r14       # r14 = i_stride

    movq    %r11, %rax
    salq    $3, %rax         # rax = n*8
    movq    %rax, %rbx       # rbx = j_stride

    # Timestep loop
    testq   %r10, %r10
    je      .Ldone

.Lts_loop:
    # Pass 1: src = A (r12), dst = B (r13)
    movq    %r12, %r8       # r8 = src base
    movq    %r13, %r9       # r9 = dst base

    # i from 1 to n-2
    movq    $1, %rcx        # rcx = i
.Lp1_i:
    # Check i < n-1
    leaq    -1(%r11), %rax
    cmpq    %rax, %rcx
    jge     .Lp1_i_done

    # For this i, j from 1 to n-2
    movq    $1, %rdi        # rdi = j
.Lp1_j:
    leaq    -1(%r11), %rax
    cmpq    %rax, %rdi
    jge     .Lp1_j_done

    # For this i,j, k from 1 to n-2
    movq    $1, %rdx        # rdx = k
.Lp1_k:
    leaq    -1(%r11), %rax
    cmpq    %rax, %rdx
    jge     .Lp1_k_done

    # Compute offset for (i, j, k) in bytes
    # offset = i * r14 + j * rbx + k * 8
    movq    %rcx, %rax
    imulq   %r14, %rax      # rax = i * n*n*8
    movq    %rdi, %rcx
    imulq   %rbx, %rcx      # rcx = j * n*8
    addq    %rcx, %rax      # rax = i*n*n*8 + j*n*8
    movq    %rdx, %rcx
    salq    $3, %rcx        # rcx = k*8
    addq    %rcx, %rax      # rax = total offset in bytes

    movq    %rax, %rsi      # rsi = offset

    # Load center: src[offset]
    movsd   0(%r8,%rsi), %xmm0

    # Load 6 neighbors using base+index+disp addressing
    # (i-1,j,k): offset - i_stride
    # (i+1,j,k): offset + i_stride
    # (i,j-1,k): offset - j_stride
    # (i,j+1,k): offset + j_stride
    # (i,j,k-1): offset - 8
    # (i,j,k+1): offset + 8

    # src[i-1,j,k]
    leaq    -%r14(%rsi), %rcx
    movsd   (%r8,%rcx), %xmm1
    # src[i+1,j,k]
    leaq    %r14(%rsi), %rcx
    movsd   (%r8,%rcx), %xmm2
    # src[i,j-1,k]
    leaq    -%rbx(%rsi), %rcx
    movsd   (%r8,%rcx), %xmm3
    # src[i,j+1,k]
    leaq    %rbx(%rsi), %rcx
    movsd   (%r8,%rcx), %xmm4
    # src[i,j,k-1]
    leaq    -8(%rsi), %rcx
    movsd   (%r8,%rcx), %xmm5
    # src[i,j,k+1]
    leaq    8(%rsi), %rcx
    movsd   (%r8,%rcx), %xmm6

    # Sum neighbors: xmm1 + xmm2 + xmm3 + xmm4 + xmm5 + xmm6
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    addsd   %xmm4, %xmm1
    addsd   %xmm5, %xmm1
    addsd   %xmm6, %xmm1

    # Multiply by 0.125
    mulsd   .Lc_0_125(%rip), %xmm1

    # Multiply center by 0.25
    mulsd   .Lc_0_25(%rip), %xmm0

    # dst = 0.125*neighbors_sum + 0.25*center
    addsd   %xmm0, %xmm1

    # Store to dst[offset]
    movsd   %xmm1, 0(%r9,%rsi)

.Lp1_k_done:
    addq    $1, %rdx
    jmp     .Lp1_k

.Lp1_j_done:
    addq    $1, %rdi
    jmp     .Lp1_j

.Lp1_i_done:
    addq    $1, %rcx
    jmp     .Lp1_i

    # Pass 2: src = B (r13), dst = A (r12)
    movq    %r13, %r8       # r8 = src base
    movq    %r12, %r9       # r9 = dst base

    movq    $1, %rcx        # rcx = i
.Lp2_i:
    leaq    -1(%r11), %rax
    cmpq    %rax, %rcx
    jge     .Lp2_i_done

    movq    $1, %rdi        # rdi = j
.Lp2_j:
    leaq    -1(%r11), %rax
    cmpq    %rax, %rdi
    jge     .Lp2_j_done

    movq    $1, %rdx        # rdx = k
.Lp2_k:
    leaq    -1(%r11), %rax
    cmpq    %rax, %rdx
    jge     .Lp2_k_done

    # Compute offset
    movq    %rcx, %rax
    imulq   %r14, %rax
    movq    %rdi, %rcx
    imulq   %rbx, %rcx
    addq    %rcx, %rax
    movq    %rdx, %rcx
    salq    $3, %rcx
    addq    %rcx, %rax
    movq    %rax, %rsi

    # Load center
    movsd   0(%r8,%rsi), %xmm0

    # Load neighbors
    leaq    -%r14(%rsi), %rcx
    movsd   (%r8,%rcx), %xmm1
    leaq    %r14(%rsi), %rcx
    movsd   (%r8,%rcx), %xmm2
    leaq    -%rbx(%rsi), %rcx
    movsd   (%r8,%rcx), %xmm3
    leaq    %rbx(%rsi), %rcx
    movsd   (%r8,%rcx), %xmm4
    leaq    -8(%rsi), %rcx
    movsd   (%r8,%rcx), %xmm5
    leaq    8(%rsi), %rcx
    movsd   (%r8,%rcx), %xmm6

    # Sum neighbors
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    addsd   %xmm4, %xmm1
    addsd   %xmm5, %xmm1
    addsd   %xmm6, %xmm1

    # 0.125 * neighbors_sum
    mulsd   .Lc_0_125(%rip), %xmm1

    # 0.25 * center
    mulsd   .Lc_0_25(%rip), %xmm0

    addsd   %xmm0, %xmm1

    movsd   %xmm1, 0(%r9,%rsi)

.Lp2_k_done:
    addq    $1, %rdx
    jmp     .Lp2_k

.Lp2_j_done:
    addq    $1, %rdi
    jmp     .Lp2_j

.Lp2_i_done:
    addq    $1, %rcx
    jmp     .Lp2_i

    # Next timestep
    decq    %r10
    jne     .Lts_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .section .rodata
    .p2align 3
.Lc_0_125:
    .double   0.125
.Lc_0_25:
    .double   0.25
    .previous
