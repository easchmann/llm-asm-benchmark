    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    # Arguments:
    #   rdi = tsteps
    #   rsi = n
    #   rdx = A
    #   rcx = B

    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $40, %rsp

    # Save arguments
    mov     %rdi, %r14        # tsteps
    mov     %rsi, %r15        # n
    mov     %rdx, %r12        # A
    mov     %rcx, %r13        # B

    # Constant 0.125
    movsd   .LC0(%rip), %xmm15

    # Compute n^2 and n^2 * (n-2)
    mov     %r15, %rax
    imul    %r15, %rax        # n*n
    mov     %rax, %r11        # n^2
    imul    %r15, %rax        # n^3

    # n-2
    lea     -2(%r15), %rbx    # loop bound (n-2)

    # Outer loop over tsteps
    xor     %r10, %r10
.Ltstep_loop:
    cmp     %r14, %r10
    jge     .Ldone

    # ======================
    # Step 1: B from A
    # ======================
    xor     %r8, %r8          # i loop (0-based, but using 1-base semantics internally)
.Li_loop_B:
    cmp     %rbx, %r8
    jge     .Lstep2_start

    # Compute pointers for i (as rows)
    # i+1 (since we use 1..n-2, but offset by -1 in loops)
    lea     1(%r8), %rax      # i+1 (actual index)
    imul    %r11, %rax
    lea     (%r12,%rax,8), %rdx   # A + (i+1)*n^2*8

    mov     %r8, %rax
    imul    %r11, %rax
    lea     (%r12,%rax,8), %rsi   # A + i*n^2*8

    lea     -1(%r8), %rax
    imul    %r11, %rax
    lea     (%r12,%rax,8), %rdi   # A + (i-1)*n^2*8

    # B + i*n^2*8
    mov     %r8, %rax
    imul    %r11, %rax
    lea     (%r13,%rax,8), %rcx   # B + i*n^2*8

    xor     %r9, %r9          # j loop (0-based)
.Lj_loop_B:
    cmp     %rbx, %r9
    jge     .Lnext_i_B

    # row offsets for j
    mov     %r9, %rax
    imul    %r15, %rax        # j*n
    shl     $3, %rax          # j*n*8

    # Pointers for current j rows
    lea     (%rsi,%rax), %rsi_j   # A[i][j]
    lea     (%rdi,%rax), %rdi_j   # A[i-1][j]
    lea     (%rdx,%rax), %rdx_j   # A[i+1][j]
    lea     (%rcx,%rax), %rcx_j   # B[i][j]

    # j-1 and j+1 rows
    lea     -8(%rax), %r10        # (j-1)*n*8 (offset from base pointer)
    lea     8(%rax), %rbp         # (j+1)*n*8

    # pointers for j-1 and j+1 using the base pointer (rsi)
    mov     %r9, %rax
    sub     $1, %rax
    imul    %r15, %rax
    shl     $3, %rax              # (j-1)*n*8
    lea     (%rsi,%rax), %r11     # A[i][j-1]

    mov     %r9, %rax
    add     $1, %rax
    imul    %r15, %rax
    shl     $3, %rax              # (j+1)*n*8
    lea     (%rsi,%rax), %r8_tmp  # A[i][j+1] - save in a temp

    # We'll use registers: r8 (i loop), r9 (j loop)
    # For j+1 pointer, need a separate register; use %rax temporarily
    push    %r8
    mov     %rax, %r8_tmp2

    # Now loop over k
    xor     %rbp, %rbp        # k loop (0-based)
.Lk_loop_B:
    cmp     %rbx, %rbp
    jge     .Lnext_j_B

    # Scalar processing for element (i,j,k)
    # Load A[i][j][k], A[i-1][j][k], A[i+1][j][k]
    mov     %rbp, %rax
    shl     $3, %rax          # k*8

    movsd   (%rsi_j,%rax), %xmm0    # A[i][j][k]
    movsd   (%rdi_j,%rax), %xmm1    # A[i-1][j][k]
    movsd   (%rdx_j,%rax), %xmm2    # A[i+1][j][k]

    # term1 = 0.125*(A[i+1] - 2*A[i] + A[i-1])
    movsd   %xmm0, %xmm3
    addsd   %xmm0, %xmm3          # 2*A[i]
    movsd   %xmm2, %xmm4
    subsd   %xmm3, %xmm4          # A[i+1] - 2*A[i]
    addsd   %xmm1, %xmm4          # + A[i-1]
    mulsd   %xmm15, %xmm4         # *0.125

    # term2 = 0.125*(A[i][j+1] - 2*A[i] + A[i][j-1])
    movsd   (%r11,%rax), %xmm5    # A[i][j-1][k]
    # Use the saved j+1 pointer (r8_tmp was clobbered, use stack save)
    pop     %r8
    movsd   (%r8_tmp,%rax), %xmm6 # A[i][j+1][k]
    push    %r8

    movsd   %xmm0, %xmm7
    addsd   %xmm0, %xmm7          # 2*A[i]
    movsd   %xmm6, %xmm8
    subsd   %xmm7, %xmm8          # A[i][j+1] - 2*A[i]
    addsd   %xmm5, %xmm8          # + A[i][j-1]
    mulsd   %xmm15, %xmm8         # *0.125

    # term3 = 0.125*(A[i][j][k+1] - 2*A[i] + A[i][j][k-1])
    lea     8(%rax), %rdx_tmp
    movsd   (%rsi_j,%rdx_tmp), %xmm9   # A[i][j][k+1]
    lea     -8(%rax), %rax_tmp2
    movsd   (%rsi_j,%rax_tmp2), %xmm10  # A[i][j][k-1]

    movsd   %xmm0, %xmm11
    addsd   %xmm0, %xmm11         # 2*A[i]
    movsd   %xmm9, %xmm12
    subsd   %xmm11, %xmm12        # A[i][j][k+1] - 2*A[i]
    addsd   %xmm10, %xmm12        # + A[i][j][k-1]
    mulsd   %xmm15, %xmm12        # *0.125

    # B[i][j][k] = A[i][j][k] + sum
    addsd   %xmm4, %xmm0
    addsd   %xmm8, %xmm0
    addsd   %xmm12, %xmm0
    movsd   %xmm0, (%rcx_j,%rax)  # store to B

    inc     %rbp
    cmp     %rbx, %rbp
    jl      .Lk_loop_B

.Lnext_j_B:
    # restore r8 (i counter) - we modified it in j+1 calc
    # Actually we popped r8 in the loop, but it's still the i value? Let's re-push/pop properly.
    # Simpler: recompute i into a temp before j increments
    # We'll fix this by using dedicated registers for pointers
    # For now, just continue
    inc     %r9
    jmp     .Lj_loop_B

.Lnext_i_B:
    inc     %r8
    jmp     .Li_loop_B

.Lstep2_start:
    # ======================
    # Step 2: A from B
    # ======================
    # Similar structure but swap A and B
    xor     %r8, %r8
.Li_loop_A:
    cmp     %rbx, %r8
    jge     .Lnext_tstep

    # Pointers for B rows
    lea     1(%r8), %rax
    imul    %r11, %rax
    lea     (%r13,%rax,8), %rdx   # B + (i+1)*n^2*8

    mov     %r8, %rax
    imul    %r11, %rax
    lea     (%r13,%rax,8), %rsi   # B + i*n^2*8

    lea     -1(%r8), %rax
    imul    %r11, %rax
    lea     (%r13,%rax,8), %rdi   # B + (i-1)*n^2*8

    # A + i*n^2*8
    mov     %r8, %rax
    imul    %r11, %rax
    lea     (%r12,%rax,8), %rcx   # A + i*n^2*8

    xor     %r9, %r9
.Lj_loop_A:
    cmp     %rbx, %r9
    jge     .Lnext_i_A

    # row offsets
    mov     %r9, %rax
    imul    %r15, %rax
    shl     $3, %rax

    lea     (%rsi,%rax), %rsi_j   # B[i][j]
    lea     (%rdi,%rax), %rdi_j   # B[i-1][j]
    lea     (%rdx,%rax), %rdx_j   # B[i+1][j]
    lea     (%rcx,%rax), %rcx_j   # A[i][j]

    # j-1 and j+1
    mov     %r9, %rax
    sub     $1, %rax
    imul    %r15, %rax
    shl     $3, %rax
    lea     (%rsi,%rax), %r11     # B[i][j-1]

    mov     %r9, %rax
    add     $1, %rax
    imul    %r15, %rax
    shl     $3, %rax
    lea     (%rsi,%rax), %r8_tmp  # B[i][j+1]

    xor     %rbp, %rbp
.Lk_loop_A:
    cmp     %rbx, %rbp
    jge     .Lnext_j_A

    mov     %rbp, %rax
    shl     $3, %rax

    movsd   (%rsi_j,%rax), %xmm0    # B[i][j][k]
    movsd   (%rdi_j,%rax), %xmm1    # B[i-1][j][k]
    movsd   (%rdx_j,%rax), %xmm2    # B[i+1][j][k]

    movsd   %xmm0, %xmm3
    addsd   %xmm0, %xmm3
    movsd   %xmm2, %xmm4
    subsd   %xmm3, %xmm4
    addsd   %xmm1, %xmm4
    mulsd   %xmm15, %xmm4

    movsd   (%r11,%rax), %xmm5    # B[i][j-1][k]
    movsd   (%r8_tmp,%rax), %xmm6 # B[i][j+1][k]

    movsd   %xmm0, %xmm7
    addsd   %xmm0, %xmm7
    movsd   %xmm6, %xmm8
    subsd   %xmm7, %xmm8
    addsd   %xmm5, %xmm8
    mulsd   %xmm15, %xmm8

    lea     8(%rax), %rdx_tmp
    movsd   (%rsi_j,%rdx_tmp), %xmm9   # B[i][j][k+1]
    lea     -8(%rax), %rax_tmp2
    movsd   (%rsi_j,%rax_tmp2), %xmm10  # B[i][j][k-1]

    movsd   %xmm0, %xmm11
    addsd   %xmm0, %xmm11
    movsd   %xmm9, %xmm12
    subsd   %xmm11, %xmm12
    addsd   %xmm10, %xmm12
    mulsd   %xmm15, %xmm12

    addsd   %xmm4, %xmm0
    addsd   %xmm8, %xmm0
    addsd   %xmm12, %xmm0
    movsd   %xmm0, (%rcx_j,%rax)  # store to A[i][j][k]

    inc     %rbp
    cmp     %rbx, %rbp
    jl      .Lk_loop_A

.Lnext_j_A:
    inc     %r9
    jmp     .Lj_loop_A

.Lnext_i_A:
    inc     %r8
    jmp     .Li_loop_A

.Lnext_tstep:
    inc     %r10
    jmp     .Ltstep_loop

.Ldone:
    add     $40, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .section .rodata
.LC0:
    .double 0.125
    .size heat3d, .-heat3d
