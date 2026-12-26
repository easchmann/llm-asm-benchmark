# x86-64 Linux, AT&T syntax
# void heat3d(long tsteps, long n, double *A, double *B)

    .text
    .globl heat3d
    .type heat3d, @function
    .align 16

    .section .rodata
    .align 8
.Lconst_0125:
    .quad 0x3FCA000000000000

    .section .text

heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %r10
    pushq   %r8
    pushq   %r9
    pushq   %rcx
    pushq   %rdx
    pushq   %rdi
    pushq   %rsi

    movq    %rdi, %r11          # tsteps
    movq    %rsi, %r10          # n
    movq    %rdx, %r12          # A
    movq    %rcx, %r13          # B

    # Strides
    movq    %r10, %r8
    leaq    (, %r8, 8), %r9     # stride_j = n*8
    imulq   %r10, %r10          # r10 = n*n
    leaq    (, %r10, 8), %r15   # stride_i = n*n*8
    leaq    -1(%r13, 1), %r14   # placeholder to avoid issues, will set properly

    # r10 currently holds n*n. We need n for index calculation.
    # Let's restore n in a separate register or keep n*n in r10 and calculate stride_i from original n?
    # The plan said r10 = n. But we overwrote it.
    # Let's re-plan register usage to be cleaner.
    # r10: n
    # r15: n*n*8 (stride_i_bytes)
    # r9: n*8 (stride_j_bytes)
    # We need n*n for index calculation: (i*n + j)*n + k = i*n*n + j*n + k.
    # So we need n and n*n.
    
    # Let's fix the setup:
    movq    %rsi, %r10          # r10 = n
    movq    %r10, %rax
    imulq   %r10, %rax          # rax = n*n
    movq    %rax, %r8           # save n*n in r8? No, r8 was used for stride_j calc.
    
    # Let's redo the prologue calculations cleanly.
    
    # r10 = n
    # r9 = n * 8 (stride_j_bytes)
    # r15 = n * n * 8 (stride_i_bytes)
    # We also need n*n for the index formula. Let's put n*n in a callee-saved reg? 
    # We have r12, r13, r14, r15 free after saving args.
    # r12 = A, r13 = B.
    # Let's use r14 for n*n.
    
    imulq   %r10, %r14          # r14 = n*n
    
    leaq    -1(%r10), %r8       # r8 = n-1 (limit for i, j, k)
    
    movq    %r10, %rax
    leaq    (, %rax, 8), %r9    # r9 = stride_j_bytes = n*8
    
    movq    %r14, %rax
    leaq    (, %rax, 8), %r15   # r15 = stride_i_bytes = n*n*8
    
    # Load constant 0.125
    movsd   .Lconst_0125(%rip), %xmm15

    testq   %r11, %r11
    jle     heat3d_done

time_loop:
    # Sweep A -> B
    movq    %r12, %rbx          # src = A
    movq    %r13, %rdx          # dst = B
    call    do_sweep

    # Sweep B -> A
    movq    %r13, %rbx          # src = B
    movq    %r12, %rdx          # dst = A
    call    do_sweep

    decq    %r11
    jg      time_loop

heat3d_done:
    popq    %rsi
    popq    %rdi
    popq    %rdx
    popq    %rcx
    popq    %r9
    popq    %r8
    popq    %r10
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

# do_sweep:
#   %rbx = src
#   %rdx = dst
#   %r10 = n
#   %r14 = n*n
#   %r8 = n-1
#   %r9 = stride_j_bytes (n*8)
#   %r15 = stride_i_bytes (n*n*8)
#   %xmm15 = 0.125

do_sweep:
    pushq   %r8
    pushq   %r9
    pushq   %r10
    pushq   %r11
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # r8 = n-1 (limit)
    # r10 = n
    # r14 = n*n
    # r9 = stride_j_bytes
    # r15 = stride_i_bytes

    # i loop: i from 1 to n-2 (inclusive), i.e., i < n-1
    movq    $1, %r12

i_loop:
    # check i <= n-2, which is i < n-1
    # since r8 = n-1, we check if i < r8
    # wait, if n=3, n-1=2. i goes 1..1.
    # condition: i <= n-2.
    # n-2 = (n-1) - 1 = r8 - 1.
    # so i < r8 is correct for i in 1..n-2.
    cmpq    %r8, %r12
    jge     i_loop_end

    # j loop: j from 1 to n-2
    movq    $1, %r13

j_loop:
    cmpq    %r8, %r13
    jge     j_loop_end

    # k loop: k from 1 to n-2
    movq    $1, %r11

k_loop:
    cmpq    %r8, %r11
    jge     k_loop_end

    # Calculate linear index for (i, j, k)
    # index = i * n*n + j * n + k
    # r12 = i, r13 = j, r11 = k
    # r14 = n*n, r10 = n
    
    movq    %r12, %rax
    imulq   %r14, %rax          # rax = i * n*n
    leaq    (%rax, %r13, %r10), %rax # rax += j * n (LEA doesn't work like this for 3 operands with multipliers unless scaled)
    # LEA form: lea (base + index*scale), reg
    # We need i*n*n + j*n + k.
    # Let's do:
    # rax = i * n*n
    # rbx is source base, don't clobber.
    # use rdi, rsi as temp? They are saved.
    
    # Recalculate index properly
    movq    %r12, %rax
    imulq   %r14, %rax          # rax = i * n*n
    
    movq    %r13, %rdi
    imulq   %r10, %rdi          # rdi = j * n
    addq    %rax, %rdi          # rdi = i*n*n + j*n
    addq    %r11, %rdi          # rdi = index
    
    leaq    (, %rdi, 8), %rdi   # rdi = index * 8 (byte offset)
    
    leaq    (%rbx, %rdi, 1), %rsi # rsi = &src[i,j,k]

    # Load neighbors
    # src[i,j,k]
    movsd   (%rsi), %xmm0
    
    # src[i-1,j,k] = rsi - stride_i_bytes
    movq    %rsi, %rax
    subq    %r15, %rax
    movsd   (%rax), %xmm1
    
    # src[i+1,j,k] = rsi + stride_i_bytes
    movq    %rsi, %rax
    addq    %r15, %rax
    movsd   (%rax), %xmm2
    
    # src[i,j-1,k] = rsi - stride_j_bytes
    movq    %rsi, %rax
    subq    %r9, %rax
    movsd   (%rax), %xmm3
    
    # src[i,j+1,k] = rsi + stride_j_bytes
    movq    %rsi, %rax
    addq    %r9, %rax
    movsd   (%rax), %xmm4
    
    # src[i,j,k-1] = rsi - 8
    leaq    -8(%rsi), %rax
    movsd   (%rax), %xmm5
    
    # src[i,j,k+1] = rsi + 8
    leaq    8(%rsi), %rax
    movsd   (%rax), %xmm6

    # Compute laplacian sum of neighbors
    addsd   %xmm2, %xmm1        # xmm1 = down + up (i-1 + i+1)
    addsd   %xmm3, %xmm1        # + left_j
    addsd   %xmm4, %xmm1        # + right_j
    addsd   %xmm5, %xmm1        # + left_z
    addsd   %xmm6, %xmm1        # + right_z
    
    # B = A + 0.125 * (Neighbors - 6*A)
    # = 0.125 * (Neighbors + 2*A)
    
    # 2*A
    movsd   %xmm0, %xmm7
    addsd   %xmm0, %xmm7        # xmm7 = 2*A
    addsd   %xmm7, %xmm1        # xmm1 = Neighbors + 2*A
    
    # * 0.125
    mulsd   %xmm15, %xmm1       # xmm1 = result

    # Store to dst[i,j,k]
    leaq    (%rdx, %rdi, 1), %rsi # rsi = &dst[i,j,k] (rdi still has byte offset)
    movsd   %xmm1, (%rsi)

    incq    %r11
    jmp     k_loop

k_loop_end:
    incq    %r13
    jmp     j_loop

j_loop_end:
    incq    %r12
    jmp     i_loop

i_loop_end:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %r11
    popq    %r10
    popq    %r9
    popq    %r8
    ret

.size heat3d, .-heat3d
