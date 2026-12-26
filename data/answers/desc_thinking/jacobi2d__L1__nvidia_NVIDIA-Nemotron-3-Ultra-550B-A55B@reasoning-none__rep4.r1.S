.globl jacobi2d
.type jacobi2d, @function

jacobi2d:
.LFB0:
        .cfi_startproc
        endbr64
        pushq   %rbp
        .cfi_def_cfa_offset 16
        .cfi_offset 6, -16
        pushq   %rbx
        .cfi_def_cfa_offset 24
        .cfi_offset 3, -24
        pushq   %r12
        .cfi_def_cfa_offset 32
        .cfi_offset 12, -32
        pushq   %r13
        .cfi_def_cfa_offset 40
        .cfi_offset 13, -40
        pushq   %r14
        .cfi_def_cfa_offset 48
        .cfi_offset 14, -48
        pushq   %r15
        .cfi_def_cfa_offset 56
        .cfi_offset 15, -56

        movq    %rdi, %r14        # tsteps
        movq    %rsi, %r15        # n
        movq    %rdx, %r12        # A
        movq    %rcx, %r13        # B

        vmovsd  .LC0(%rip), %xmm0 # 0.2
        vbroadcastsd %xmm0, %ymm0 # ymm0 = 0.2

        movq    %r15, %rax
        imulq   $8, %rax          # row_stride = n * 8

        testq   %r14, %r14
        je      .Lend

.Ltstep_loop:
        # --- Step 1: Compute B from A ---
        movq    $1, %rdi          # i = 1
.Louter_i_loop_B:
        cmpq    %r15, %rdi
        jge     .Louter_i_loop_B_end

        # Calculate pointers for row i
        leaq    (%r12,%rdi,8), %r8        # &A[i][0]
        leaq    (%r13,%rdi,8), %r9        # &B[i][0]
        leaq    (%r12,%rdi,8), %r10
        subq    %rax, %r10                # &A[i-1][0]
        leaq    (%r12,%rdi,8), %r11
        addq    %rax, %r11                # &A[i+1][0]

        movq    $1, %rsi                  # j = 1
.Linner_j_loop_B:
        cmpq    %r15, %rsi
        jge     .Linner_j_loop_B_end

        # Check if 4 elements fit in the interior (j+3 <= n-2  =>  j <= n-5)
        leaq    3(%rsi), %rbx
        cmpq    %r15, %rbx
        jge     .Linner_j_loop_B_end

        # Load 4 values of current row A[i][j-1 .. j+2]
        vmovupd (%r8,%rsi,8), %ymm1
        # Load 4 values of row above A[i-1][j-1 .. j+2]
        vmovupd (%r10,%rsi,8), %ymm2
        # Load 4 values of row below A[i+1][j-1 .. j+2]
        vmovupd (%r11,%rsi,8), %ymm3

        vaddpd  %ymm2, %ymm1, %ymm1   # A[i] + A[i-1]
        vaddpd  %ymm3, %ymm1, %ymm1   # + A[i+1]

        # Left neighbor: A[i][j-1 .. j+1]
        vmovupd -8(%r8,%rsi,8), %ymm2
        # Right neighbor: A[i][j+1 .. j+3]
        vmovupd 8(%r8,%rsi,8), %ymm3

        vaddpd  %ymm2, %ymm1, %ymm1   # + Left
        vaddpd  %ymm3, %ymm1, %ymm1   # + Right

        vmulpd  %ymm0, %ymm1, %ymm1   # * 0.2

        vmovupd %ymm1, (%r9,%rsi,8)   # Store to B

        addq    $4, %rsi
        jmp     .Linner_j_loop_B
.Linner_j_loop_B_end:

        addq    $1, %rdi
        jmp     .Louter_i_loop_B
.Louter_i_loop_B_end:

        # --- Step 2: Compute A from B ---
        movq    $1, %rdi          # i = 1
.Louter_i_loop_A:
        cmpq    %r15, %rdi
        jge     .Louter_i_loop_A_end

        leaq    (%r13,%rdi,8), %r8        # &B[i][0]
        leaq    (%r12,%rdi,8), %r9        # &A[i][0]
        leaq    (%r13,%rdi,8), %r10
        subq    %rax, %r10                # &B[i-1][0]
        leaq    (%r13,%rdi,8), %r11
        addq    %rax, %r11                # &B[i+1][0]

        movq    $1, %rsi                  # j = 1
.Linner_j_loop_A:
        cmpq    %r15, %rsi
        jge     .Linner_j_loop_A_end

        # Check if 4 elements fit in the interior
        leaq    3(%rsi), %rbx
        cmpq    %r15, %rbx
        jge     .Linner_j_loop_A_end

        vmovupd (%r8,%rsi,8), %ymm1
        vmovupd (%r10,%rsi,8), %ymm2
        vmovupd (%r11,%rsi,8), %ymm3

        vaddpd  %ymm2, %ymm1, %ymm1
        vaddpd  %ymm3, %ymm1, %ymm1

        vmovupd -8(%r8,%rsi,8), %ymm2
        vmovupd 8(%r8,%rsi,8), %ymm3

        vaddpd  %ymm2, %ymm1, %ymm1
        vaddpd  %ymm3, %ymm1, %ymm1

        vmulpd  %ymm0, %ymm1, %ymm1

        vmovupd %ymm1, (%r9,%rsi,8)

        addq    $4, %rsi
        jmp     .Linner_j_loop_A
.Linner_j_loop_A_end:

        addq    $1, %rdi
        jmp     .Louter_i_loop_A
.Louter_i_loop_A_end:

        decq    %r14
        jne     .Ltstep_loop

.Lend:
        popq    %r15
        .cfi_def_cfa_offset 48
        popq    %r14
        .cfi_def_cfa_offset 40
        popq    %r13
        .cfi_def_cfa_offset 32
        popq    %r12
        .cfi_def_cfa_offset 24
        popq    %rbx
        .cfi_def_cfa_offset 16
        popq    %rbp
        .cfi_def_cfa_offset 8
        ret
        .cfi_endproc
.LFE0:
        .size   jacobi2d, .-jacobi2d

        .section .rodata
        .align 8
.LC0:
        .long   0x9999999a
        .long   0x3fc

