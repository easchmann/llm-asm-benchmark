/* call-id: 845154 */
.text
.globl mvt
.type mvt, @function

# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
# rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A

mvt:
    testq   %rdi, %rdi
    jle     .Ldone

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save args since we need registers
    movq    %rdi, %r10          # n
    movq    %rsi, %r11          # x1
    movq    %rdx, %r12          # x2
    movq    %rcx, %r13          # y_1
    movq    %r8,  %r14          # y_2
    movq    %r9,  %r15          # A

    xorq    %rax, %rax          # i = 0

.Lrow_loop:
    # Compute row base pointer: A + i*n*8
    movq    %rax, %rbx
    imulq   %r10, %rbx
    leaq    (%r15,%rbx,8), %r9  # r9 = &A[i*n]  (row i start, reused for both passes)

    # ---- sum1 = dot(A[i,:], y_1) ----
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rcx, %rcx          # j = 0
    movq    %r10, %rdx
    andq    $-4, %rdx           # n rounded down to multiple of 4

.Lsum1_vec:
    cmpq    %rdx, %rcx
    jge     .Lsum1_tail_setup
    vmovupd (%r9,%rcx,8), %ymm1
    vmovupd (%r13,%rcx,8), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0
    addq    $4, %rcx
    jmp     .Lsum1_vec

.Lsum1_tail_setup:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, %xmm0, %xmm3   # xmm3 = scalar accumulator

.Lsum1_tail:
    cmpq    %r10, %rcx
    jge     .Lsum1_done
    vmovsd  (%r9,%rcx,8), %xmm1
    vmovsd  (%r13,%rcx,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm3, %xmm3
    incq    %rcx
    jmp     .Lsum1_tail

.Lsum1_done:
    # x1[i] += sum1
    vmovsd  (%r11,%rax,8), %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%r11,%rax,8)

    # ---- x2 += A[i,:]^T contribution: for each j, x2[j] += A[i,j]*y_2[i] ----
    vmovsd  (%r14,%rax,8), %xmm5     # scalar y_2[i]
    vmovddup %xmm5, %xmm5
    vinsertf128 $1, %xmm5, %ymm5, %ymm5   # broadcast y_2[i] to ymm5

    xorq    %rcx, %rcx
.Lcol_vec:
    cmpq    %rdx, %rcx
    jge     .Lcol_tail_prep
    vmovupd (%r9,%rcx,8), %ymm1        # A[i, j..j+3]
    vmovupd (%r12,%rcx,8), %ymm2       # x2[j..j+3]
    vfmadd231pd %ymm1, %ymm5, %ymm2
    vmovupd %ymm2, (%r12,%rcx,8)
    addq    $4, %rcx
    jmp     .Lcol_vec

.Lcol_tail_prep:
    vmovsd  (%r14,%rax,8), %xmm5      # reload scalar form for tail
.Lcol_tail:
    cmpq    %r10, %rcx
    jge     .Lrow_next
    vmovsd  (%r9,%rcx,8), %xmm1
    vmulsd  %xmm5, %xmm1, %xmm1
    vmovsd  (%r12,%rcx,8), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r12,%rcx,8)
    incq    %rcx
    jmp     .Lcol_tail

.Lrow_next:
    incq    %rax
    cmpq    %r10, %rax
    jl      .Lrow_loop

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx

.Ldone:
    vzeroupper
    ret

.size mvt, .-mvt
