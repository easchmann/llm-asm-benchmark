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

        # Calculate useful values
        lea     -2(%r13), %r9           # n-2 (max index for interior)
        lea     -1(%r13), %r10          # n-1 (loop bound)
        
        # Precompute constants
        vbroadcastsd    .LC0(%rip), %ymm0       # 0.125
        vbroadcastsd    .LC1(%rip), %ymm1       # 2.0

        # Main time-step loop
.Ltloop:
        test    %r12, %r12
        jle     .Ldone

        # --- First pass: compute B from A ---
        mov     $1, %rax                # i = 1
.Liloop1:
        cmp     %r10, %rax
        jge     .Lpass1done

        # Calculate base offset for row i: (i*n)*n
        mov     %rax, %rbx
        imul    %r13, %rbx
        imul    %r13, %rbx
        mov     %rbx, %r11              # row_offset_i

        mov     $1, %rbx                # j = 1
.Ljloop1:
        cmp     %r10, %rbx
        jge     .Lnext_i1

        # Calculate base offset: (i*n + j)*n
        mov     %rax, %rcx
        imul    %r13, %rcx
        add     %rbx, %rcx
        imul    %r13, %rcx
        mov     %rcx, %r8               # base offset for (i,j,0)

        mov     $1, %rcx                # k = 1
.Lkloop1:
        cmp     %r10, %rcx
        jge     .Lnext_j1

        # Calculate various offsets for A
        # offset = (i*n + j)*n + k
        mov     %r8, %rdx
        add     %rcx, %rdx              # base + k
        lea     (%r14,%rdx,8), %rsi     # &A[i][j][k]

        # A[i][j][k-1]
        lea     -1(%rsi), %rdi
        # A[i][j][k+1]
        lea     8(%rsi), %r9

        # A[i+1][j][k]
        mov     %rax, %r10
        inc     %r10
        imul    %r13, %r10
        add     %rbx, %r10
        imul    %r13, %r10
        add     %rcx, %r10
        lea     (%r14,%r10,8), %r10

        # A[i-1][j][k]
        mov     %rax, %r11
        dec     %r11
        imul    %r13, %r11
        add     %rbx, %r11
        imul    %r13, %r11
        add     %rcx, %r11
        lea     (%r14,%r11,8), %r11

        # A[i][j+1][k]
        mov     %rbx, %r???
        # Use rbp as temp
        mov     %rbx, %rbp
        inc     %rbp
        imul    %r13, %rbp
        add     %rbp, %rbp
        # Fix: compute properly
        mov     %rbx, %rbp
        inc     %rbp
        imul    %r13, %rbp
        add     %rcx, %rbp
        imul    %r13, %rbp
        add     %rax, %rbp
        lea     (%r14,%rbp,8), %rbp

        # A[i][j-1][k]
        mov     %rbx, %r???
        mov     %rbx, %r???
        # Use r13 as temp (save/restore)
        mov     %rbx, %r???
        # Let's use rdi for j-1 offset, rsi for j+1
        # This is getting messy - let me restructure

        # Clean implementation:
        # Use the formula directly with integer offsets
        
        # Load center
        vmovsd  (%rsi), %xmm2
        vbroadcastsd %xmm2, %ymm2

        # Load neighbors
        vmovsd  -8(%rsi), %xmm3         # A[i][j][k-1]
        vmovsd  8(%rsi), %xmm4          # A[i][j][k+1]
        
        # A[i+1][j][k]
        lea     (%rsi,%r13,8), %r9
        # Actually, A[i+1] is offset by n^2 * 8
        mov     %r13, %r10
        imul    %r13, %r10
        lea     (%rsi,%r10,8), %r10     # &A[i+1][j][k]
        vmovsd  (%r10), %xmm5

        # A[i-1][j][k]
        lea     (%rsi,%r13,8), %r9      # don't use
        mov     %r13, %r11
        imul    %r13, %r11
        neg     %r11
        lea     (%rsi,%r11,8), %r11     # &A[i-1][j][k]
        vmovsd  (%r11), %xmm6

        # A[i][j+1][k] - offset by n*8
        lea     (%rsi,%r13,8), %r9
        vmovsd  (%r9), %xmm7

        # A[i][j-1][k]
        lea     (%rsi,%r13,8), %r9
        sub     $16, %r9
        vmovsd  (%r9), %xmm8

        # Compute: 0.125*(A[i+1] + A[i-1] - 2*center)
        vsubpd  %ymm1, %ymm0, %ymm9     # temp
        # Actually, use proper computation:
        vmulpd  %ymm1, %ymm2, %ymm9     # 2*center
        vsubpd  %ymm5, %ymm9, %ymm9     # 2*center - A[i+1]  (wait, wrong order)
        # Correct:
        vaddpd  %ymm5, %ymm6, %ymm9     # A[i+1] + A[i-1]
        vsubpd  %ymm9, %ymm2, %ymm9     # center - (A[i+1]+A[i-1])
        vsubpd  %ymm9, %ymm2, %ymm9     # 2*center - (A[i+1]+A[i-1])
        # Actually let's do it properly:
        vaddpd  %ymm5, %ymm6, %ymm9     # A[i+1]+A[i-1]
        vsubpd  %ymm2, %ymm9, %ymm9     # A[i+1]+A[i-1]-center
        vsubpd  %ymm2, %ymm9, %ymm9     # A[i+1]+A[i-1]-2*center
        vmulpd  %ymm0, %ymm9, %ymm9     # 0.125*(...)

        # Compute: 0.125*(A[j+1] + A[j-1] - 2*center)
        vaddpd  %ymm7, %ymm8, %ymm10
        vsubpd  %ymm2, %ymm10, %ymm10
        vsubpd  %ymm2, %ymm10, %ymm10
        vmulpd  %ymm0, %ymm10, %ymm10

        # Compute: 0.125*(A[k+1] + A[k-1] - 2*center)
        vaddpd  %ymm4, %ymm3, %ymm11
        vsubpd  %ymm2, %ymm11, %ymm11
        vsubpd  %ymm2, %ymm11, %ymm11
        vmulpd  %ymm0, %ymm11, %ymm11

        # result = center + term1 + term2 + term3
        vaddpd  %ymm9, %ymm2, %ymm12
        vaddpd  %ymm10, %ymm12, %ymm12
        vaddpd  %ymm11, %ymm12, %ymm12

        # Store to B[i][j][k]
        lea     (%r15,%rdx,8), %r9
        vmovsd  %xmm12, (%r9)

        inc     %rcx
        jmp     .Lkloop1

.Lnext_j1:
        inc     %rbx
        mov     %r10, %r13              # restore n
        jmp     .Ljloop1

.Lnext_i1:
        inc     %rax
        mov     %r10, %r13
        jmp     .Liloop1

.Lpass1done:
        # --- Second pass: compute A from B (swap A and B) ---
        mov     $1, %rax                # i = 1
.Liloop2:
        cmp     %r10, %rax
        jge     .Lpass2done

        mov     $1, %rbx                # j = 1
.Ljloop2:
        cmp     %r10, %rbx
        jge     .Lnext_i2

        # Calculate base offset: (i*n + j)*n
        mov     %rax, %rcx
        imul    %r13, %rcx
        add     %rbx, %rcx
        imul    %r13, %rcx
        mov     %rcx, %r8

        mov     $1, %rcx                # k = 1
.Lkloop2:
        cmp     %r10, %rcx
        jge     .Lnext_j2

        # offset and center
        mov     %r8, %rdx
        add     %rcx, %rdx
        lea     (%r15,%rdx,8), %rsi     # &B[i][j][k]
        vmovsd  (%rsi), %xmm2
        vbroadcastsd %xmm2, %ymm2

        # neighbors in B
        vmovsd  -8(%rsi), %xmm3         # B[i][j][k-1]
        vmovsd  8(%rsi), %xmm4          # B[i][j][k+1]

        # B[i+1][j][k]
        mov     %r13, %r10
        imul    %r13, %r10
        lea     (%rsi,%r10,8), %r10
        vmovsd  (%r10), %xmm5

        # B[i-1][j][k]
        mov     %r13, %r11
        imul    %r13, %r11
        neg     %r11
        lea     (%rsi,%r11,8), %r11
        vmovsd  (%r11), %xmm6

        # B[i][j+1][k]
        lea     (%rsi,%r13,8), %r9
        vmovsd  (%r9), %xmm7

        # B[i][j-1][k]
        lea     (%rsi,%r13,8), %r9
        sub     $16, %r9
        vmovsd  (%r9), %xmm8

        # Compute same as before
        vaddpd  %ymm5, %ymm6, %ymm9
        vsubpd  %ymm2, %ymm9, %ymm9
        vsubpd  %ymm2, %ymm9, %ymm9
        vmulpd  %ymm0, %ymm9, %ymm9

        vaddpd  %ymm7, %ymm8, %ymm10
        vsubpd  %ymm2, %ymm10, %ymm10
        vsubpd  %ymm2, %ymm10, %ymm10
        vmulpd  %ymm0, %ymm10, %ymm10

        vaddpd  %ymm4, %ymm3, %ymm11
        vsubpd  %ymm2, %ymm11, %ymm11
        vsubpd  %ymm2, %ymm11, %ymm11
        vmulpd  %ymm0, %ymm11, %ymm11

        vaddpd  %ymm9, %ymm2, %ymm12
        vaddpd  %ymm10, %ymm12, %ymm12
        vaddpd  %ymm11, %ymm12, %ymm12

        # Store to A
        lea     (%r14,%rdx,8), %r9
        vmovsd  %xmm12, (%r9)

        inc     %rcx
        jmp     .Lkloop2

.Lnext_j2:
        inc     %rbx
        mov     %r10, %r13
        jmp     .Ljloop2

.Lnext_i2:
        inc     %rax
        mov     %r10, %r13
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
        .size   heat3d, .-heat3d
