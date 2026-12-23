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

    movq    %rdi, %r11          # tsteps
    movq    %rsi, %r10          # n
    movq    %rdx, %r12          # A
    movq    %rcx, %r13          # B

    # Load constant 0.125
    movsd   .Lconst_0125(%rip), %xmm15

    testq   %r11, %r11
    jle     heat3d_done

time_loop:
    # Sweep A -> B
    movq    %r12, %rbx          # src = A
    movq    %r13, %rdx          # dst = B
    # Setup strides for do_sweep
    movq    %r10, %rax
    imulq   %r10, %rax          # rax = n*n
    movq    %rax, %r14          # r14 = n*n
    movq    %r14, %r8
    leaq    (, %r8, 8), %r8     # r8 = n*n*8 (stride_i_bytes)
    movq    %r10, %r9
    leaq    (, %r9, 8), %r9     # r9 = n*8 (stride_j_bytes)
    leaq    -1(%r10), %r10      # r10 = n-1 (limit for i,j,k)
    
    call    do_sweep

    # Sweep B -> A
    movq    %r13, %rbx          # src = B
    movq    %r12, %rdx          # dst = A
    # Strides are already set in r8, r9, r10, r14
    call    do_sweep

    decq    %r11
    jg      time_loop

heat3d_done:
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

do_sweep:
    pushq   %r12
    pushq   %r13
    pushq   %r11
    pushq   %r10

    # r12 = i, r13 = j, r11 = k
    # r10 = n-1
    # r14 = n*n
    # r8 = stride_i_bytes
    # r9 = stride_j_bytes
    # rbx = src
    # rdx = dst

    movq    $1, %r12

i_loop:
    cmpq    %r10, %r12
    jge     i_loop_end

    movq    $1, %r13

j_loop:
    cmpq    %r10, %r13
    jge     j_loop_end

    movq    $1, %r11

k_loop:
    cmpq    %r10, %r11
    jge     k_loop_end

    # Calculate byte offset for (i, j, k)
    # index = i*n*n + j*n + k
    # We need n for j*n. n = r10 + 1.
    # Let's use rsi for temp offset, rax for index.
    
    # rax = i * n*n
    movq    %r12, %rax
    imulq   %r14, %rax
    
    # r10 is n-1. n = r10 + 1.
    # We need j * n.
    # lea can't add r10+1 easily in one instruction without clobbering.
    # We saved r10, so we can use it.
    # But we need n in a register for the multiply.
    # Let's load n into a temp register or calculate (j * (r10+1)).
    # j * (n) = j * (r10 + 1) = j * r10 + j.
    
    movq    %r13, %rsi
    imulq   %r10, %rsi          # rsi = j * (n-1)
    addq    %r13, %rsi          # rsi = j * (n-1) + j = j * n
    addq    %rax, %rsi          # rsi = i*n*n + j*n
    addq    %r11, %rsi          # rsi = index
    
    leaq    (, %rsi, 8), %rsi   # rsi = index * 8 (byte offset)
    
    leaq    (%rbx, %rsi, 1), %rax # rax = &src[i,j,k]

    # Load neighbors
    movsd   (%rax), %xmm0
    
    movq    %rax, %rdi
    subq    %r8, %rdi           # rdi = &src[i-1,j,k]
    movsd   (%rdi), %xmm1
    
    movq    %rax, %rdi
    addq    %r8, %rdi           # rdi = &src[i+1,j,k]
    movsd   (%rdi), %xmm2
    
    movq    %rax, %rdi
    subq    %r9, %rdi           # rdi = &src[i,j-1,k]
    movsd   (%rdi), %xmm3
    
    movq    %rax, %rdi
    addq    %r9, %rdi           # rdi = &src[i,j+1,k]
    movsd   (%rdi), %xmm4
    
    leaq    -8(%rax), %rdi      # rdi = &src[i,j,k-1]
    movsd   (%rdi), %xmm5
    
    leaq    8(%rax), %rdi       # rdi = &src[i,j,k+1]
    movsd   (%rdi), %xmm6

    # Compute sum of 6 neighbors
    addsd   %xmm2, %xmm1        # (i-1) + (i+1)
    addsd   %xmm3, %xmm1        # + (j-1)
    addsd   %xmm4, %xmm1        # + (j+1)
    addsd   %xmm5, %xmm1        # + (k-1)
    addsd   %xmm6, %xmm1        # + (k+1)
    
    # Add 2 * center
    movsd   %xmm0, %xmm7
    addsd   %xmm0, %xmm7        # 2 * center
    addsd   %xmm7, %xmm1        # Sum
    
    # Multiply by 0.125
    mulsd   %xmm15, %xmm1       # Result

    # Store to dst[i,j,k]
    leaq    (%rdx, %rsi, 1), %rax # rax = &dst[i,j,k]
    movsd   %xmm1, (%rax)

    incq    %r11
    jmp     k_loop

k_loop_end:
    incq    %r13
    jmp     j_loop

j_loop_end:
    incq    %r12
    jmp     i_loop

i_loop_end:
    popq    %r10
    popq    %r11
    popq    %r13
    popq    %r12
    ret

.size heat3d, .-heat3d
