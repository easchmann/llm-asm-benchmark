# x86-64 Linux, System V calling convention
# void heat3d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

.text
.globl heat3d
.type heat3d, @function
heat3d:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx

    # Save XMM0-XMM15
    movapd  %xmm0,  8*0(%rsp)
    movapd  %xmm1,  8*1(%rsp)
    movapd  %xmm2,  8*2(%rsp)
    movapd  %xmm3,  8*3(%rsp)
    movapd  %xmm4,  8*4(%rsp)
    movapd  %xmm5,  8*5(%rsp)
    movapd  %xmm6,  8*6(%rsp)
    movapd  %xmm7,  8*7(%rsp)
    movapd  %xmm8,  8*8(%rsp)
    movapd  %xmm9,  8*9(%rsp)
    movapd  %xmm10, 8*10(%rsp)
    movapd  %xmm11, 8*11(%rsp)
    movapd  %xmm12, 8*12(%rsp)
    movapd  %xmm13, 8*13(%rsp)
    movapd  %xmm14, 8*14(%rsp)
    movapd  %xmm15, 8*15(%rsp)

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    movq    %rdi, %r12   # tsteps
    movq    %rsi, %r13   # n
    movq    %rdx, %r14   # A
    movq    %rcx, %r15   # B

    # Check if tsteps > 0 and n >= 3
    cmpq    $0, %r12
    jle     .Ldone
    cmpq    $3, %r13
    jle     .Ldone

    # Precompute n*n and constants
    movq    %r13, %rbx
    imulq   %r13, %rbx       # rbx = n*n

    # Load constants
    # 0.125 = 0x3FC0000000000000
    # 0.25 = 0x3FE0000000000000
    movq    $0x3FC0000000000000, %r11  # r11 = 0.125 bits
    movq    $0x3FE0000000000000, %r10  # r10 = 0.25 bits

.Lt_loop:
    # === Pass 1: B[i,j,k] = f(A[...]) ===
    movq    $1, %r9          # i = 1
.Lp1_i:
    cmpq    %r13, %r9
    jge     .Lp1_done

    movq    $1, %r8          # j = 1
.Lp1_j:
    cmpq    %r13, %r8
    jge     .Lp1_next_i

    movq    $1, %rcx         # k = 1
.Lp1_k:
    cmpq    %r13, %rcx
    jge     .Lp1_next_j

    # idx = (i*n + j)*n + k
    movq    %r9, %rax
    imulq   %r13, %rax       # i*n
    addq    %r8, %rax        # i*n + j
    imulq   %r13, %rax       # (i*n+j)*n
    addq    %rcx, %rax       # idx

    # Pointers
    leaq    (%r14, %rax, 8), %r11  # A + idx*8
    leaq    (%r15, %rax, 8), %r10  # B + idx*8

    # Load A values
    movsd   0(%r11), %xmm0       # A[i,j,k]
    movsd   0(%r11, %rbx, 8), %xmm1   # A[i+1,j,k] (offset n*n*8)
    movsd   -0(%r11, %rbx, 8), %xmm2  # A[i-1,j,k] (offset -n*n*8)
    movsd   0(%r11, %r13, 8), %xmm3   # A[i,j+1,k] (offset n*8)
    movsd   -0(%r11, %r13, 8), %xmm4  # A[i,j-1,k] (offset -n*8)
    movsd   8(%r11), %xmm5       # A[i,j,k+1]
    movsd   -8(%r11), %xmm6      # A[i,j,k-1]

    # sum6 = xmm1 + xmm2 + xmm3 + xmm4 + xmm5 + xmm6
    addsd   %xmm2, %xmm1
    addsd   %xmm4, %xmm3
    addsd   %xmm6, %xmm5
    addsd   %xmm3, %xmm1
    addsd   %xmm5, %xmm1

    # 0.125 * sum6
    movq    $0x3FC0000000000000, %rax
    movsd   %rax, %xmm7
    mulsd   %xmm7, %xmm1

    # 0.25 * center
    movq    $0x3FE0000000000000, %rax
    movsd   %rax, %xmm7
    mulsd   %xmm7, %xmm0

    # result
    addsd   %xmm0, %xmm1

    # Store to B
    movsd   %xmm1, 0(%r10)

    incq    %rcx
    jmp     .Lp1_k

.Lp1_next_j:
    incq    %r8
    jmp     .Lp1_j

.Lp1_next_i:
    incq    %r9
    jmp     .Lp1_i

.Lp1_done:

    # === Pass 2: A[i,j,k] = f(B[...]) ===
    movq    $1, %r9          # i = 1
.Lp2_i:
    cmpq    %r13, %r9
    jge     .Lp2_done

    movq    $1, %r8          # j = 1
.Lp2_j:
    cmpq    %r13, %r8
    jge     .Lp2_next_i

    movq    $1, %rcx         # k = 1
.Lp2_k:
    cmpq    %r13, %rcx
    jge     .Lp2_next_j

    # idx = (i*n + j)*n + k
    movq    %r9, %rax
    imulq   %r13, %rax
    addq    %r8, %rax
    imulq   %r13, %rax
    addq    %rcx, %rax

    # Pointers
    leaq    (%r15, %rax, 8), %r11  # B + idx*8 (input)
    leaq    (%r14, %rax, 8), %r10  # A + idx*8 (output)

    # Load B values
    movsd   0(%r11), %xmm0       # B[i,j,k]
    movsd   0(%r11, %rbx, 8), %xmm1   # B[i+1,j,k]
    movsd   -0(%r11, %rbx, 8), %xmm2  # B[i-1,j,k]
    movsd   0(%r11, %r13, 8), %xmm3   # B[i,j+1,k]
    movsd   -0(%r11, %r13, 8), %xmm4  # B[i,j-1,k]
    movsd   8(%r11), %xmm5       # B[i,j,k+1]
    movsd   -8(%r11), %xmm6      # B[i,j,k-1]

    # sum6
    addsd   %xmm2, %xmm1
    addsd   %xmm4, %xmm3
    addsd   %xmm6, %xmm5
    addsd   %xmm3, %xmm1
    addsd   %xmm5, %xmm1

    # 0.125 * sum6
    movq    $0x3FC0000000000000, %rax
    movsd   %rax, %xmm7
    mulsd   %xmm7, %xmm1

    # 0.25 * center
    movq    $0x3FE0000000000000, %rax
    movsd   %rax, %xmm7
    mulsd   %xmm7, %xmm0

    # result
    addsd   %xmm0, %xmm1

    # Store to A
    movsd   %xmm1, 0(%r10)

    incq    %rcx
    jmp     .Lp2_k

.Lp2_next_j:
    incq    %r8
    jmp     .Lp2_j

.Lp2_next_i:
    incq    %r9
    jmp     .Lp2_i

.Lp2_done:

    # Decrement tsteps
    decq    %r12
    cmpq    $0, %r12
    jg      .Lt_loop

.Ldone:
    # Restore XMM0-XMM15
    movapd  8*0(%rsp), %xmm0
    movapd  8*1(%rsp), %xmm1
    movapd  8*2(%rsp), %xmm2
    movapd  8*3(%rsp), %xmm3
    movapd  8*4(%rsp), %xmm4
    movapd  8*5(%rsp), %xmm5
    movapd  8*6(%rsp), %xmm6
    movapd  8*7(%rsp), %xmm7
    movapd  8*8(%rsp), %xmm8
    movapd  8*9(%rsp), %xmm9
    movapd  8*10(%rsp), %xmm10
    movapd  8*11(%rsp), %xmm11
    movapd  8*12(%rsp), %xmm12
    movapd  8*13(%rsp), %xmm13
    movapd  8*14(%rsp), %xmm14
    movapd  8*15(%rsp), %xmm15

    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

.size heat3d, .-heat3d
