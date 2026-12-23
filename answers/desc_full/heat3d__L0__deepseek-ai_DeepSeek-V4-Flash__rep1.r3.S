        .text
        .globl  heat3d
        .type   heat3d, @function

# void heat3d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

heat3d:
        push    %rbp
        mov     %rsp, %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        # Save parameters
        mov     %rdi, %r12              # tsteps
        mov     %rsi, %r13              # n
        mov     %rdx, %r14              # A
        mov     %rcx, %r15              # B

        # Calculate inner loop bound: n-1
        lea     -1(%r13), %r10          # loop bound for i, j, k

        # Precompute constants
        vbroadcastsd    .LC0(%rip), %ymm8       # 0.125
        vbroadcastsd    .LC1(%rip), %ymm9       # 2.0

        # Main time-step loop
.Ltloop:
        test    %r12, %r12
        jle     .Ldone

        # --- First pass: compute B from A ---
        mov     $1, %rax                # i = 1
.Liloop1:
        cmp     %r10, %rax
        jge     .Lpass1done

        # Precompute i*n^2 offset
        mov     %rax, %rbx
        imul    %r13, %rbx
        imul    %r13, %rbx
        mov     %rbx, %r11              # i * n^2

        mov     $1, %rbx                # j = 1
.Ljloop1:
        cmp     %r10, %rbx
        jge     .Lnext_i1

        # Compute base offset: (i*n + j)*n = i*n^2 + j*n
        mov     %r11, %rcx
        mov     %rbx, %rdx
        imul    %r13, %rdx
        add     %rdx, %rcx              # base offset

        mov     $1, %rdx                # k = 1
.Lkloop1:
        cmp     %r10, %rdx
        jge     .Lnext_j1

        # Compute offset = base + k
        lea     (%rcx,%rdx), %r8
        lea     (%r14,%r8,8), %rsi      # &A[i][j][k]
        lea     (%r15,%r8,8), %rdi      # &B[i][j][k]

        # Load center
        vmovsd  (%rsi), %xmm0
        vbroadcastsd %xmm0, %ymm0

        # A[i][j][k-1]
        vmovsd  -8(%rsi), %xmm1
        # A[i][j][k+1]
        vmovsd  8(%rsi), %xmm2

        # A[i+1][j][k] - add n^2*8
        mov     %r13, %r9
        imul    %r13, %r9
        lea     (%rsi,%r9,8), %r9
        vmovsd  (%r9), %xmm3

        # A[i-1][j][k] - subtract n^2*8
        mov     %r13, %r9
        imul    %r13, %r9
        neg     %r9
        lea     (%rsi,%r9,8), %r9
        vmovsd  (%r9), %xmm4

        # A[i][j+1][k] - add n*8
        lea     (%rsi,%r13,8), %r9
        vmovsd  (%r9), %xmm5

        # A[i][j-1][k] - subtract n*8
        mov     %r13, %r9
        neg     %r9
        lea     (%rsi,%r9,8), %r9
        vmovsd  (%r9), %xmm6

        # Compute term1 = 0.125 * (A[i+1] + A[i-1] - 2*center)
        vaddpd  %ymm3, %ymm4, %ymm10
        vsubpd  %ymm0, %ymm10, %ymm10
        vsubpd  %ymm0, %ymm10, %ymm10
        vmulpd  %ymm8, %ymm10, %ymm10

        # Compute term2 = 0.125 * (A[j+1] + A[j-1] - 2*center)
        vaddpd  %ymm5, %ymm6, %ymm11
        vsubpd  %ymm0, %ymm11, %ymm11
        vsubpd  %ymm0, %ymm11, %ymm11
        vmulpd  %ymm8, %ymm11, %ymm11

        # Compute term3 = 0.125 * (A[k+1] + A[k-1] - 2*center)
        vaddpd  %ymm2, %ymm1, %ymm12
        vsubpd  %ymm0, %ymm12, %ymm12
        vsubpd  %ymm0, %ymm12, %ymm12
        vmulpd  %ymm8, %ymm12, %ymm12

        # result = center + term1 + term2 + term3
        vaddpd  %ymm10, %ymm0, %ymm13
        vaddpd  %ymm11, %ymm13, %ymm13
        vaddpd  %ymm12, %ymm13, %ymm13

        # Store to B[i][j][k]
        vmovsd  %xmm13, (%rdi)

        inc     %rdx
        jmp     .Lkloop1

.Lnext_j1:
        inc     %rbx
        jmp     .Ljloop1

.Lnext_i1:
        inc     %rax
        jmp     .Liloop1

.Lpass1done:
        # --- Second pass: compute A from B (swap roles) ---
        mov     $1, %rax                # i = 1
.Liloop2:
        cmp     %r10, %rax
        jge     .Lpass2done

        mov     %rax, %rbx
        imul    %r13, %rbx
        imul    %r13, %rbx
        mov     %rbx, %r11              # i * n^2

        mov     $1, %rbx                # j = 1
.Ljloop2:
        cmp     %r10, %rbx
        jge     .Lnext_i2

        mov     %r11, %rcx
        mov     %rbx, %rdx
        imul    %r13, %rdx
        add     %rdx, %rcx              # base offset

        mov     $1, %rdx                # k = 1
.Lkloop2:
        cmp     %r10, %rdx
        jge     .Lnext_j2

        lea     (%rcx,%rdx), %r8
        lea     (%r15,%r8,8), %rsi      # &B[i][j][k]
        lea     (%r14,%r8,8), %rdi      # &A[i][j][k]

        vmovsd  (%rsi), %xmm0
        vbroadcastsd %xmm0, %ymm0

        # B[i][j][k-1]
        vmovsd  -8(%rsi), %xmm1
        # B[i][j][k+1]
        vmovsd  8(%rsi), %xmm2

        # B[i+1][j][k] - add n^2*8
        mov     %r13, %r9
        imul    %r13, %r9
        lea     (%rsi,%r9,8), %r9
        vmovsd  (%r9), %xmm3

        # B[i-1][j][k] - subtract n^2*8
        mov     %r13, %r9
        imul    %r13, %r9
        neg     %r9
        lea     (%rsi,%r9,8), %r9
        vmovsd  (%r9), %xmm4

        # B[i][j+1][k] - add n*8
        lea     (%rsi,%r13,8), %r9
        vmovsd  (%r9), %xmm5

        # B[i][j-1][k] - subtract n*8
        mov     %r13, %r9
        neg     %r9
        lea     (%rsi,%r9,8), %r9
        vmovsd  (%r9), %xmm6

        # Compute term1 = 0.125 * (B[i+1] + B[i-1] - 2*center)
        vaddpd  %ymm3, %ymm4, %ymm10
        vsubpd  %ymm0, %ymm10, %ymm10
        vsubpd  %ymm0, %ymm10, %ymm10
        vmulpd  %ymm8, %ymm10, %ymm10

        # Compute term2 = 0.125 * (B[j+1] + B[j-1] - 2*center)
        vaddpd  %ymm5, %ymm6, %ymm11
        vsubpd  %ymm0, %ymm11, %ymm11
        vsubpd  %ymm0, %ymm11, %ymm11
        vmulpd  %ymm8, %ymm11, %ymm11

        # Compute term3 = 0.125 * (B[k+1] + B[k-1] - 2*center)
        vaddpd  %ymm2, %ymm1, %ymm12
        vsubpd  %ymm0, %ymm12, %ymm12
        vsubpd  %ymm0, %ymm12, %ymm12
        vmulpd  %ymm8, %ymm12, %ymm12

        # result = center + term1 + term2 + term3
        vaddpd  %ymm10, %ymm0, %ymm13
        vaddpd  %ymm11, %ymm13, %ymm13
        vaddpd  %ymm12, %ymm13, %ymm13

        vmovsd  %xmm13, (%rdi)

        inc     %rdx
        jmp     .Lkloop2

.Lnext_j2:
        inc     %rbx
        jmp     .Ljloop2

.Lnext_i2:
        inc     %rax
        jmp     .Liloop2

.Lpass2done:
        dec     %r12
        jmp     .Ltloop

.Ldone:
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret

        .section .rodata
.LC0:   .double 0.125
.LC1:   .double 2.0
        .size   heat3d, .Ldone-heat3d
