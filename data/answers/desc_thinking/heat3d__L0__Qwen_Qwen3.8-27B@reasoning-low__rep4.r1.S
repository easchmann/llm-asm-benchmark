	.text
	.globl heat3d
	.type heat3d, @function

heat3d:
    pushq   %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %r11
    pushq   %r10
    pushq   %r9
    pushq   %r8
    movq    %rsp, %rbp

    # System V ABI: rdi=tsteps, rsi=n, rdx=A, rcx=B
    movq    %rdx, %r12          # r12 = A
    movq    %rcx, %r13          # r13 = B
    movq    %rsi, %r14          # r14 = n
    movq    %rdi, %r8           # r8  = tsteps

    movq    %rsi, %r15
    imulq   %rsi, %r15          # r15 = n*n

    movq    %rsi, %r10
    decq    %r10                # r10 = n-1 (loop bound: i,j < n-1)

    # Pre-compute strides in bytes
    movq    %r15, %rax
    salq    $3, %rax            # rax = n*n*8 (i-stride)
    movq    %r14, %rbx
    salq    $3, %rbx            # rbx = n*8 (j-stride)

.Ltime_loop:
    # ==================== Phase 1: B = f(A) ====================
    movl    $1, %r9d            # i = 1
.Lp1_i:
    cmpq    %r9, %r10
    jge     .Lp1_i_done

    movl    $1, %r11d           # j = 1
.Lp1_j:
    cmpq    %r11, %r10
    jge     .Lp1_j_done

    # byte offset of (i, j, 1) = (i*n^2 + j*n + 1) * 8
    movq    %r9, %r11
    imulq   %r15, %r11
    movq    %r9, %r10
    imulq   %r14, %r10
    addq    %r10, %r11
    addq    $1, %r11
    salq    $3, %r11

    lea     (%r12, %r11, 1), %rcx   # rcx = &A[i,j,1]
    lea     (%r13, %r11, 1), %rdx   # rdx = &B[i,j,1]

    movq    %r14, %rsi
    subq    $2, %rsi                # rsi = n-2 (k count)

    vmovupd .LC_0125(%rip), %ymm14  # ymm14 = 0.125

.Lp1_vec:
    cmpq    $8, %rsi
    jl      .Lp1_vec_done

    vmovupd -8(%rcx), %ymm0         # A[i,j,k-1 .. k+6]
    vmovupd (%rcx), %ymm1           # A[i,j,k .. k+7]
    vmovupd 8(%rcx), %ymm2          # A[i,j,k+1 .. k+8]

    movq    %rcx, %r10
    subq    %rax, %r10
    vmovupd (%r10), %ymm3           # A[i-1,j,k .. k+7]
    vmovupd (%rcx, %rax, 1), %ymm4  # A[i+1,j,k .. k+7]

    movq    %rcx, %r10
    subq    %rbx, %r10
    vmovupd (%r10), %ymm5           # A[i,j-1,k .. k+7]
    vmovupd (%rcx, %rbx, 1), %ymm6  # A[i,j+1,k .. k+7]

    vaddpd  %ymm1, %ymm1, %ymm7     # 2*center
    vaddpd  %ymm0, %ymm7, %ymm7
    vaddpd  %ymm2, %ymm7, %ymm7
    vaddpd  %ymm3, %ymm7, %ymm7
    vaddpd  %ymm4, %ymm7, %ymm7
    vaddpd  %ymm5, %ymm7, %ymm7
    vaddpd  %ymm6, %ymm7, %ymm7
    vmulpd  %ymm14, %ymm7, %ymm7    # * 0.125

    vmovupd %ymm7, (%rdx)

    addq    $64, %rcx
    addq    $64, %rdx
    subq    $8, %rsi
    jmp     .Lp1_vec

.Lp1_vec_done:
    vzeroupper
    jle     .Lp1_done

.Lp1_scalar:
    movsd   -8(%rcx), %xmm0
    movsd   (%rcx), %xmm1
    movsd   8(%rcx), %xmm2
    movq    %rcx, %r10
    subq    %rax, %r10
    movsd   (%r10), %xmm3
    movsd   (%rcx, %rax, 1), %xmm4
    movq    %rcx, %r10
    subq    %rbx, %r10
    movsd   (%r10), %xmm5
    movsd   (%rcx, %rbx, 1), %xmm6

    addsd   %xmm1, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    addsd   %xmm4, %xmm1
    addsd   %xmm5, %xmm1
    addsd   %xmm6, %xmm1
    mulsd   .LC_0125(%rip), %xmm1

    movsd   %xmm1, (%rdx)

    addq    $8, %rcx
    addq    $8, %rdx
    decq    %rsi
    jle     .Lp1_done
    jmp     .Lp1_scalar
.Lp1_done:

    incq    %r11
    jmp     .Lp1_j_done
.Lp1_j_done:
    incq    %r9
    jmp     .Lp1_i_done
.Lp1_i_done:

    # ==================== Phase 2: A = f(B) ====================
    movl    $1, %r9d
.Lp2_i:
    cmpq    %r9, %r10
    jge     .Lp2_i_done

    movl    $1, %r11d
.Lp2_j:
    cmpq    %r11, %r10
    jge     .Lp2_j_done

    movq    %r9, %r11
    imulq   %r15, %r11
    movq    %r9, %r10
    imulq   %r14, %r10
    addq    %r10, %r11
    addq    $1, %r11
    salq    $3, %r11

    lea     (%r13, %r11, 1), %rcx   # rcx = &B[i,j,1] (source)
    lea     (%r12, %r11, 1), %rdx   # rdx = &A[i,j,1] (dest)

    movq    %r14, %rsi
    subq    $2, %rsi

    vmovupd .LC_0125(%rip), %ymm14

.Lp2_vec:
    cmpq    $8, %rsi
    jl      .Lp2_vec_done

    vmovupd -8(%rcx), %ymm0
    vmovupd (%rcx), %ymm1
    vmovupd 8(%rcx), %ymm2

    movq    %rcx, %r10
    subq    %rax, %r10
    vmovupd (%r10), %ymm3
    vmovupd (%rcx, %rax, 1), %ymm4

    movq    %rcx, %r10
    subq    %rbx, %r10
    vmovupd (%r10), %ymm5
    vmovupd (%rcx, %rbx, 1), %ymm6

    vaddpd  %ymm1, %ymm1, %ymm7
    vaddpd  %ymm0, %ymm7, %ymm7
    vaddpd  %ymm2, %ymm7, %ymm7
    vaddpd  %ymm3, %ymm7, %ymm7
    vaddpd  %ymm4, %ymm7, %ymm7
    vaddpd  %ymm5, %ymm7, %ymm7
    vaddpd  %ymm6, %ymm7, %ymm7
    vmulpd  %ymm14, %ymm7, %ymm7

    vmovupd %ymm7, (%rdx)

    addq    $64, %rcx
    addq    $64, %rdx
    subq    $8, %rsi
    jmp     .Lp2_vec

.Lp2_vec_done:
    vzeroupper
    jle     .Lp2_done

.Lp2_scalar:
    movsd   -8(%rcx), %xmm0
    movsd   (%rcx), %xmm1
    movsd   8(%rcx), %xmm2
    movq    %rcx, %r10
    subq    %rax, %r10
    movsd   (%r10), %xmm3
    movsd   (%rcx, %rax, 1), %xmm4
    movq    %rcx, %r10
    subq    %rbx, %r10
    movsd   (%r10), %xmm5
    movsd   (%rcx, %rbx, 1), %xmm6

    addsd   %xmm1, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    addsd   %xmm4, %xmm1
    addsd   %xmm5, %xmm1
    addsd   %xmm6, %xmm1
    mulsd   .LC_0125(%rip), %xmm1

    movsd   %xmm1, (%rdx)

    addq    $8, %rcx
    addq    $8, %rdx
    decq    %rsi
    jle     .Lp2_done
    jmp     .Lp2_scalar
.Lp2_done:

    incq    %r11
    jmp     .Lp2_j_done
.Lp2_j_done:
    incq    %r9
    jmp     .Lp2_i_done
.Lp2_i_done:

    decq    %r8
    jnz     .Ltime_loop

    vzeroupper
    popq    %r8
    popq    %r9
    popq    %r10
    popq    %r11
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

.size heat3d, .-heat3d

.section .rodata
.align 16
.LC_0125:
    .double 0.125, 0.125, 0.125, 0.125, 0.125, 0.125, 0.125, 0.125

.section .note.GNU-stack
