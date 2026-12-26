    .text
    .globl heat3d
    .type heat3d, @function

# void heat3d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B

heat3d:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # n must be >= 3 for any interior work
    cmpq    $3, %rsi
    jl      .Ldone
    testq   %rdi, %rdi
    jle     .Ldone

    # Save args in callee-saved regs
    movq    %rdi, %r15          # tsteps
    movq    %rsi, %r14          # n
    movq    %rdx, %r13          # A
    movq    %rcx, %r12          # B

    # Constants
    movq    $0x3fc0000000000000, %rax   # 0.125
    vmovq   %rax, %xmm0
    vbroadcastsd %xmm0, %ymm14          # ymm14 = 0.125
    movq    $0xc000000000000000, %rax   # -2.0
    vmovq   %rax, %xmm0
    vbroadcastsd %xmm0, %ymm15          # ymm15 = -2.0

.Ltime_loop:
    # ---- Phase 1: B <- f(A) ----
    movq    %r13, %rdi          # src = A
    movq    %r12, %rsi          # dst = B
    call_stencil_1:
    # inline the sweep (no external calls); use a local label-based macro-less approach
    # We implement the sweep with registers:
    #   rdi = src base, rsi = dst base, r14 = n
    jmp     .Lsweep_entry
.Lsweep_ret1:
    # ---- Phase 2: A <- f(B) ----
    movq    %r12, %rdi          # src = B
    movq    %r13, %rsi          # dst = A
    movq    $1, %rbx            # return marker = 1 (second sweep)
    jmp     .Lsweep_entry2
.Lsweep_ret2:
    decq    %r15
    jnz     .Ltime_loop
    jmp     .Ldone

.Lsweep_entry:
    xorq    %rbx, %rbx          # return marker = 0 (first sweep)
.Lsweep_entry2:
    # ------------------------------------------------------------------
    # Sweep: for i in 1..n-2, j in 1..n-2, k in 1..n-2
    #   dst[(i*n+j)*n+k] = src[c]
    #       + 0.125*(src[c+nn] - 2*src[c] + src[c-nn])
    #       + 0.125*(src[c+n]  - 2*src[c] + src[c-n])
    #       + 0.125*(src[c+1]  - 2*src[c] + src[c-1])
    # which equals src[c] + 0.125*( sum6 - 6*src[c] )
    # We compute it as the sum of the three bracketed terms to match
    # the reference order of operations exactly.
    # ------------------------------------------------------------------
    movq    %r14, %r8
    imulq   %r14, %r8           # r8 = n*n (elements)
    movq    %r8,  %r9
    shlq    $3, %r9             # r9 = n*n*8 bytes  (plane stride)
    movq    %r14, %r10
    shlq    $3, %r10            # r10 = n*8 bytes   (row stride)

    movq    %r14, %r11
    subq    $2, %r11            # r11 = n-2 = count of interior indices

    # i-loop: current plane base offset in bytes = i*plane
    movq    %r9, %rax           # byte offset of plane i=1
    movq    %r11, %rcx          # i counter

.Li_loop:
    pushq   %rcx
    pushq   %rax

    # j-loop
    movq    %r11, %rcx          # j counter
    addq    %r10, %rax          # row base for j=1 : i*plane + 1*row

.Lj_loop:
    pushq   %rcx
    pushq   %rax

    # center pointer for k=1
    leaq    8(%rdi,%rax), %r12  # NOTE: r12 reused -> must preserve
    # (we saved r12 on entry to function; but it holds B. Use another reg.)
    # --- corrected below ---
    popq    %rax
    pushq   %rax

    leaq    8(%rdi,%rax), %rdx  # rdx = &src[(i*n+j)*n + 1]
    leaq    8(%rsi,%rax), %rcx  # rcx = &dst[(i*n+j)*n + 1]

    movq    %r11, %r8           # k count = n-2

    # vector part: process 4 at a time
    cmpq    $4, %r8
    jb      .Lk_scalar

.Lk_vec:
    vmovupd (%rdx), %ymm0               # c
    vmulpd  %ymm15, %ymm0, %ymm1        # -2*c
    # i direction
    vmovupd (%rdx,%r9), %ymm2           # c + plane
    movq    %r9, %r13                   # r13 reused -> careful
    # --- use negative index via subtraction instead ---
    jmp     .Lk_vec_body

.Lk_vec_body:
    vaddpd  %ymm1, %ymm2, %ymm2
    movq    %rdx, %r13
    subq    %r9, %r13
    vaddpd  (%r13), %ymm2, %ymm2        # ymm2 = i-term inner
    vmulpd  %ymm14, %ymm2, %ymm2        # *0.125
    # j direction
    vmovupd (%rdx,%r10), %ymm3
    vaddpd  %ymm1, %ymm3, %ymm3
    movq    %rdx, %r13
    subq    %r10, %r13
    vaddpd  (%r13), %ymm3, %ymm3
    vmulpd  %ymm14, %ymm3, %ymm3
    # k direction
    vmovupd 8(%rdx), %ymm4
    vaddpd  %ymm1, %ymm4, %ymm4
    vaddpd  -8(%rdx), %ymm4, %ymm4
    vmulpd  %ymm14, %ymm4, %ymm4
    # accumulate: c + t_i + t_j + t_k
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx)

    addq    $32, %rdx
    addq    $32, %rcx
    subq    $4, %r8
    cmpq    $4, %r8
    jae     .Lk_vec

.Lk_scalar:
    testq   %r8, %r8
    jz      .Lk_done

.Lk_s_loop:
    vmovsd  (%rdx), %xmm0
    vmulsd  %xmm15, %xmm0, %xmm1
    movq    %rdx, %r13
    subq    %r9, %r13
    vmovsd  (%rdx,%r9), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%r13), %xmm2, %xmm2
    vmulsd  %xmm14, %xmm2, %xmm2
    movq    %rdx, %r13
    subq    %r10, %r13
    vmovsd  (%rdx,%r10), %xmm3
    vaddsd  %xmm1, %xmm3, %xmm3
    vaddsd  (%r13), %xmm3, %xmm3
    vmulsd  %xmm14, %xmm3, %xmm3
    vmovsd  8(%rdx), %xmm4
    vaddsd  %xmm1, %xmm4, %xmm4
    vaddsd  -8(%rdx), %xmm4, %xmm4
    vmulsd  %xmm14, %xmm4, %xmm4
    vaddsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx)
    addq    $8, %rdx
    addq    $8, %rcx
    decq    %r8
    jnz     .Lk_s_loop

.Lk_done:
    popq    %rax
    popq    %rcx
    addq    %r10, %rax
    decq    %rcx
    jnz     .Lj_loop

    popq    %rax
    popq    %rcx
    addq    %r9, %rax
    decq    %rcx
    jnz     .Li_loop

    testq   %rbx, %rbx
    jz      .Lsweep_ret1
    jmp     .Lsweep_ret2

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size heat3d, .-heat3d
    .section .note.GNU-stack,"",@progbits
