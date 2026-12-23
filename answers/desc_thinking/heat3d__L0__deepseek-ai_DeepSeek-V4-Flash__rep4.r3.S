        .text
        .globl  heat3d
heat3d:
        # rdi = tsteps, rsi = n, rdx = A, rcx = B
        
        # Preserve callee-saved registers
        push    %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        
        # Save arguments
        mov     %rdi, %r15          # tsteps
        mov     %rsi, %r14          # n
        mov     %rdx, %r13          # A
        mov     %rcx, %r12          # B
        
        # Constants
        movsd   .Ldouble_pt125(%rip), %xmm14 # 0.125
        
        # n-2 = interior limit
        mov     %r14, %rbp
        sub     $2, %rbp            # rbp = n-2
        
        # Outer time loop
.Ltime_loop:
        # -------------------------
        # FIRST PASS: A -> B
        # -------------------------
        
        # i loop: 1 to n-2
        mov     $1, %rbx            # i = 1
.Li_loop_AtoB:
        cmp     %rbp, %rbx
        jge     .Lend_i_loop_AtoB
        
        # j loop: 1 to n-2
        mov     $1, %r9             # j = 1
.Lj_loop_AtoB:
        cmp     %rbp, %r9
        jge     .Lend_j_loop_AtoB
        
        # Compute base offset for (i,j) in both A and B
        # index = ((i*n)+j)*n
        mov     %rbx, %rax
        imul    %r14, %rax          # i*n
        add     %r9, %rax           # + j
        imul    %r14, %rax          # * n
        
        # Pointers for A[i][j] and B[i][j]
        lea     (%r13,%rax,8), %r10 # A_ptr for this (i,j)
        lea     (%r12,%rax,8), %r11 # B_ptr for this (i,j)
        
        # Pre-compute pointers for neighboring i planes
        # A[i+1][j][k] base
        mov     %rbx, %rax
        add     $1, %rax
        imul    %r14, %rax
        add     %r9, %rax
        imul    %r14, %rax
        lea     (%r13,%rax,8), %rsi # A_i_plus_1_base
        
        # A[i-1][j][k] base
        mov     %rbx, %rax
        sub     $1, %rax
        imul    %r14, %rax
        add     %r9, %rax
        imul    %r14, %rax
        lea     (%r13,%rax,8), %rdi # A_i_minus_1_base
        
        # A[i][j+1][k] base
        mov     %rbx, %rax
        imul    %r14, %rax
        add     %r9, %rax
        add     $1, %rax
        imul    %r14, %rax
        lea     (%r13,%rax,8), %r8  # A_j_plus_1_base
        
        # A[i][j-1][k] base
        mov     %rbx, %rax
        imul    %r14, %rax
        add     %r9, %rax
        sub     $1, %rax
        imul    %r14, %rax
        lea     (%r13,%rax,8), %rcx # A_j_minus_1_base
        
        # k loop: 1 to n-2
        mov     $1, %rdx            # k = 1
.Lk_loop_AtoB:
        cmp     %rbp, %rdx
        jge     .Lend_k_loop_AtoB
        
        # Load A[i+1][j][k]
        movsd   (%rsi,%rdx,8), %xmm0   # A[i+1][j][k]
        # Load A[i-1][j][k]
        addsd   (%rdi,%rdx,8), %xmm0   # + A[i-1][j][k]
        
        # Load A[i][j][k]
        movsd   (%r10,%rdx,8), %xmm2   # center = A[i][j][k]
        addsd   %xmm2, %xmm0           # + center
        
        # Load A[i][j+1][k]
        addsd   (%r8,%rdx,8), %xmm0    # + A[i][j+1][k]
        # Load A[i][j-1][k]
        addsd   (%rcx,%rdx,8), %xmm0   # + A[i][j-1][k]
        
        # Load A[i][j][k-1] and A[i][j][k+1]
        movsd   -8(%r10,%rdx,8), %xmm1 # A[i][j][k-1]
        addsd   %xmm1, %xmm0           # + A[i][j][k-1]
        movsd   8(%r10,%rdx,8), %xmm1  # A[i][j][k+1]
        addsd   %xmm1, %xmm0           # + A[i][j][k+1]
        
        # Now compute: 0.125 * (sum - 6*center) + center
        # sum in xmm0, center in xmm2
        # Compute 6*center
        movsd   %xmm2, %xmm1
        addsd   %xmm2, %xmm1           # 2c
        addsd   %xmm2, %xmm1           # 3c
        addsd   %xmm2, %xmm1           # 4c
        addsd   %xmm2, %xmm1           # 5c
        addsd   %xmm2, %xmm1           # 6c
        
        subsd   %xmm1, %xmm0           # sum - 6c
        mulsd   %xmm14, %xmm0          # 0.125 * (sum-6c)
        addsd   %xmm2, %xmm0           # + center
        
        # Store to B[i][j][k]
        movsd   %xmm0, (%r11,%rdx,8)
        
        inc     %rdx
        jmp     .Lk_loop_AtoB
.Lend_k_loop_AtoB:
        
        inc     %r9
        jmp     .Lj_loop_AtoB
.Lend_j_loop_AtoB:
        
        inc     %rbx
        jmp     .Li_loop_AtoB
.Lend_i_loop_AtoB:
        
        # -------------------------
        # SECOND PASS: B -> A
        # -------------------------
        
        # i loop: 1 to n-2
        mov     $1, %rbx
.Li_loop_BtoA:
        cmp     %rbp, %rbx
        jge     .Lend_i_loop_BtoA
        
        # j loop: 1 to n-2
        mov     $1, %r9
.Lj_loop_BtoA:
        cmp     %rbp, %r9
        jge     .Lend_j_loop_BtoA
        
        # Compute base offset for (i,j) in both B and A
        mov     %rbx, %rax
        imul    %r14, %rax
        add     %r9, %rax
        imul    %r14, %rax
        
        # Pointers for B[i][j] and A[i][j]
        lea     (%r12,%rax,8), %r10   # B_ptr
        lea     (%r13,%rax,8), %r11   # A_ptr
        
        # Pre-compute pointers for neighboring i planes
        # B[i+1][j][k] base
        mov     %rbx, %rax
        add     $1, %rax
        imul    %r14, %rax
        add     %r9, %rax
        imul    %r14, %rax
        lea     (%r12,%rax,8), %rsi   # B_i_plus_1_base
        
        # B[i-1][j][k] base
        mov     %rbx, %rax
        sub     $1, %rax
        imul    %r14, %rax
        add     %r9, %rax
        imul    %r14, %rax
        lea     (%r12,%rax,8), %rdi   # B_i_minus_1_base
        
        # B[i][j+1][k] base
        mov     %rbx, %rax
        imul    %r14, %rax
        add     %r9, %rax
        add     $1, %rax
        imul    %r14, %rax
        lea     (%r12,%rax,8), %r8    # B_j_plus_1_base
        
        # B[i][j-1][k] base
        mov     %rbx, %rax
        imul    %r14, %rax
        add     %r9, %rax
        sub     $1, %rax
        imul    %r14, %rax
        lea     (%r12,%rax,8), %rcx   # B_j_minus_1_base
        
        # k loop: 1 to n-2
        mov     $1, %rdx
.Lk_loop_BtoA:
        cmp     %rbp, %rdx
        jge     .Lend_k_loop_BtoA
        
        # Load B[i+1][j][k]
        movsd   (%rsi,%rdx,8), %xmm0   # B[i+1][j][k]
        # Load B[i-1][j][k]
        addsd   (%rdi,%rdx,8), %xmm0   # + B[i-1][j][k]
        
        # Load B[i][j][k]
        movsd   (%r10,%rdx,8), %xmm2   # center = B[i][j][k]
        addsd   %xmm2, %xmm0           # + center
        
        # Load B[i][j+1][k]
        addsd   (%r8,%rdx,8), %xmm0    # + B[i][j+1][k]
        # Load B[i][j-1][k]
        addsd   (%rcx,%rdx,8), %xmm0   # + B[i][j-1][k]
        
        # Load B[i][j][k-1] and B[i][j][k+1]
        movsd   -8(%r10,%rdx,8), %xmm1 # B[i][j][k-1]
        addsd   %xmm1, %xmm0           # + B[i][j][k-1]
        movsd   8(%r10,%rdx,8), %xmm1  # B[i][j][k+1]
        addsd   %xmm1, %xmm0           # + B[i][j][k+1]
        
        # Compute: 0.125 * (sum - 6*center) + center
        movsd   %xmm2, %xmm1
        addsd   %xmm2, %xmm1           # 2c
        addsd   %xmm2, %xmm1           # 3c
        addsd   %xmm2, %xmm1           # 4c
        addsd   %xmm2, %xmm1           # 5c
        addsd   %xmm2, %xmm1           # 6c
        
        subsd   %xmm1, %xmm0           # sum - 6c
        mulsd   %xmm14, %xmm0          # 0.125 * (sum-6c)
        addsd   %xmm2, %xmm0           # + center
        
        # Store to A[i][j][k]
        movsd   %xmm0, (%r11,%rdx,8)
        
        inc     %rdx
        jmp     .Lk_loop_BtoA
.Lend_k_loop_BtoA:
        
        inc     %r9
        jmp     .Lj_loop_BtoA
.Lend_j_loop_BtoA:
        
        inc     %rbx
        jmp     .Li_loop_BtoA
.Lend_i_loop_BtoA:
        
        # Decrement tsteps counter
        dec     %r15
        jnz     .Ltime_loop
        
        # Restore registers
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret
        
        .section .rodata
.Ldouble_pt125:
        .double 0.125
