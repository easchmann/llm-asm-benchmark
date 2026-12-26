### heat3d.S
### void heat3d(long tsteps, long n, double *A, double *B)

    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Copy arguments to callee-saved registers
    movq    %rdi, %r12          # tsteps
    movq    %rsi, %r13          # n
    movq    %rdx, %r14          # A
    movq    %rcx, %r15          # B

    # Compute constants
    leaq    -2(%r13), %rbp      # n-2 (interior count)
    imulq   $8, %r13, %rbx      # n_bytes = n * 8
    movq    %r13, %rax
    imulq   %r13, %rax          # n^2
    shlq    $3, %rax            # n2_bytes = n^2 * 8
    movq    %rax, %r10          # keep n2_bytes in r10

    # Constant 0.125
    movsd   .LC0(%rip), %xmm7
    vbroadcastsd %xmm7, %ymm7   # ymm7 = 0.125

    # Outer loop over tsteps
.Ltstep_loop:
    # Phase 1: B = A + 0.125*(D_i A + D_j A + D_k A)
    movq    %r14, %rsi          # src = A
    movq    %r15, %rdi          # dst = B
    call    .Lcompute_phase

    # Phase 2: A = B + 0.125*(D_i B + D_j B + D_k B)
    movq    %r15, %rsi          # src = B
    movq    %r14, %rdi          # dst = A
    call    .Lcompute_phase

    decq    %r12
    jnz     .Ltstep_loop

    # Restore callee-saved
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.Lcompute_phase:
    # Input: %rsi = src, %rdi = dst, %r13 = n, %rbp = n-2, %rbx = n*8, %r10 = n^2*8
    # Uses: %rax = i, %rcx = j, %rdx = j*n_bytes (row offset), %r8 = k, %r9 = vector_end
    #       %r11 = j-1 offset, %r12 was saved so we use %r9 for j+1 offset temporarily
    #       (Note: %r12 is callee-saved, so it's safe to use here, but we'll use %r9 instead)
    
    # set i = 1
    movq    $1, %rax            # i

.Li_loop:
    cmp     %rbp, %rax
    jg      .Ldone_phase        # if i > n-2, done

    # compute i*n2_bytes for base pointers
    imulq   %r10, %rax, %rdx    # i * n2_bytes (will reuse %rdx later for row offset, so copy it)

    # set j = 1
    movq    $1, %rcx            # j

.Lj_loop:
    cmp     %rbp, %rcx
    jg      .Lnext_i

    # compute j*n_bytes (row offset) and j-1, j+1 offsets
    imulq   %rbx, %rcx, %r11    # j*n_bytes
    movq    %r11, %rdx          # row offset (for center row)
    subq    %rbx, %r11          # j-1 offset
    leaq    (%rdx,%rbx), %r9    # j+1 offset

    # k vector loop: k from 1 to vector_end
    movq    $1, %r8             # k
    movq    %rbp, %r9           # temp: n-2
    subq    $1, %r9             # n-3
    shrq    $2, %r9             # (n-3)/4
    shlq    $2, %r9             # *4
    addq    $1, %r9             # vector_end (last vector start)
    movq    %r9, %r9            # vector_end (kept in r9)

.Lk_vector:
    cmp     %r9, %r8
    jg      .Lk_scalar

    # load 7 vectors
    # center row: src + row_offset + k*8
    movq    %rsi, %rax
    addq    %rdx, %rax
    leaq    (%rax,%r8,8), %rax
    vmovupd (%rax), %ymm0        # center
    vmovupd -8(%rax), %ymm1      # k-1
    vmovupd 8(%rax), %ymm2       # k+1

    # j-1 row: src + (row_offset - n_bytes) + k*8
    movq    %rsi, %rcx
    addq    %r11, %rcx
    leaq    (%rcx,%r8,8), %rcx
    vmovupd (%rcx), %ymm3

    # j+1 row: src + (row_offset + n_bytes) + k*8
    movq    %rsi, %rcx
    addq    %r9, %rcx
    leaq    (%rcx,%r8,8), %rcx
    vmovupd (%rcx), %ymm4

    # i-1 slice: src + (i-1)*n2_bytes + row_offset + k*8
    movq    %rsi, %rcx
    subq    %r10, %rcx
    addq    %rdx, %rcx
    leaq    (%rcx,%r8,8), %rcx
    vmovupd (%rcx), %ymm5

    # i+1 slice: src + (i+1)*n2_bytes + row_offset + k*8
    movq    %rsi, %rcx
    addq    %r10, %rcx
    addq    %rdx, %rcx
    leaq    (%rcx,%r8,8), %rcx
    vmovupd (%rcx), %ymm6

    # compute: sum = (ymm1 + ymm2 - 2*ymm0) + (ymm3+ymm4-2*ymm0) + (ymm5+ymm6-2*ymm0)
    vaddpd  %ymm1, %ymm2, %ymm1   # k neighbors sum
    vsubpd  %ymm0, %ymm1, %ymm1
    vsubpd  %ymm0, %ymm1, %ymm1   # -2*center

    vaddpd  %ymm3, %ymm4, %ymm3
    vsubpd  %ymm0, %ymm3, %ymm3
    vsubpd  %ymm0, %ymm3, %ymm3

    vaddpd  %ymm5, %ymm6, %ymm5
    vsubpd  %ymm0, %ymm5, %ymm5
    vsubpd  %ymm0, %ymm5, %ymm5

    vaddpd  %ymm1, %ymm3, %ymm1
    vaddpd  %ymm5, %ymm1, %ymm1   # total delta

    vmulpd  %ymm7, %ymm1, %ymm1   # *0.125
    vaddpd  %ymm0, %ymm1, %ymm0   # final value

    # store to dst: dst + row_offset + k*8
    movq    %rdi, %rcx
    addq    %rdx, %rcx
    leaq    (%rcx,%r8,8), %rcx
    vmovupd %ymm0, (%rcx)

    addq    $4, %r8
    jmp     .Lk_vector

.Lk_scalar:
    # scalar tail from k = vector_end+1 to n-2
    movq    %r9, %r8
    incq    %r8
.Lk_scalar_loop:
    cmp     %rbp, %r8
    jg      .Lnext_j

    # compute scalar
    # center
    movq    %rsi, %rax
    addq    %rdx, %rax
    leaq    (%rax,%r8,8), %rax
    movsd   (%rax), %xmm0        # center
    movsd   -8(%rax), %xmm1      # k-1
    movsd   8(%rax), %xmm2       # k+1

    # j-1
    movq    %rsi, %rcx
    addq    %r11, %rcx
    leaq    (%rcx,%r8,8), %rcx
    movsd   (%rcx), %xmm3

    # j+1
    movq    %rsi, %rcx
    addq    %r9, %rcx
    leaq    (%rcx,%r8,8), %rcx
    movsd   (%rcx), %xmm4

    # i-1
    movq    %rsi, %rcx
    subq    %r10, %rcx
    addq    %rdx, %rcx
    leaq    (%rcx,%r8,8), %rcx
    movsd   (%rcx), %xmm5

    # i+1
    movq    %rsi, %rcx
    addq    %r10, %rcx
    addq    %rdx, %rcx
    leaq    (%rcx,%r8,8), %rcx
    movsd   (%rcx), %xmm6

    addsd   %xmm1, %xmm2
    subsd   %xmm0, %xmm2
    subsd   %xmm0, %xmm2         # k-delta

    addsd   %xmm3, %xmm4
    subsd   %xmm0, %xmm4
    subsd   %xmm0, %xmm4         # j-delta

    addsd   %xmm5, %xmm6
    subsd   %xmm0, %xmm6
    subsd   %xmm0, %xmm6         # i-delta

    addsd   %xmm2, %xmm4
    addsd   %xmm6, %xmm4
    mulsd   %xmm7, %xmm4
    addsd   %xmm0, %xmm4

    movq    %rdi, %rcx
    addq    %rdx, %rcx
    leaq    (%rcx,%r8,8), %rcx
    movsd   %xmm4, (%rcx)

    incq    %r8
    jmp     .Lk_scalar_loop

.Lnext_j:
    incq    %rcx                # j++
    jmp     .Lj_loop

.Lnext_i:
    incq    %rax                # i++
    jmp     .Li_loop

.Ldone_phase:
    ret

    .section .rodata
.LC0:
    .double 0.125
.Lend_heat3d:
    .size heat3d, .Lend_heat3d - heat3d
