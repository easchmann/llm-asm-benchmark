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
    sub     $56, %rsp

    # Save arguments
    mov     %rdi, %r14        # tsteps
    mov     %rsi, %r15        # n
    mov     %rdx, %r12        # A
    mov     %rcx, %r13        # B

    # Constants
    movsd   .LC0(%rip), %xmm15   # 0.125
    
    # Compute n^2 and n^2 * (n-2) (for index computations)
    mov     %r15, %rax
    imul    %r15, %rax        # n*n
    mov     %rax, %r11        # n^2
    imul    %r15, %rax        # n^3
    
    # Compute loop bounds for i (1..n-2)
    lea     -2(%r15), %rbx    # n-2
    
    # Outer loop over tsteps
    xor     %r10, %r10        # tstep counter
.Ltstep_loop:
    cmp     %r14, %r10
    jge     .Ldone
    
    # Step 1: B from A
    xor     %r8, %r8          # i loop (0..n-3 in terms of n-2)
.Li_loop_B:
    cmp     %rbx, %r8
    jge     .Lstep2_start
    
    lea     1(%r8), %rax      # i+1
    imul    %r11, %rax        # (i+1)*n^2
    mov     %rax, %r9
    lea     (%r12,%r9,8), %r9  # A + (i+1)*n^2*8
    add     %r13, %rax        # B + (i+1)*n^2*8 (base for B, i+1)
    mov     %rax, %rsi_ptr_B  # store for later
    # Actually need proper offsets - let's restructure.
    
    # Compute offset for i (0-based)
    mov     %r8, %rax
    imul    %r11, %rax        # i*n^2
    mov     %rax, %rdi_base
    add     %r12, %rax        # A + i*n^2
    mov     %rax, %rsi        # pointer to A[i]
    mov     %r12, %rax
    add     %rax, %rdi_base
    # Actually, let's just do direct computation.
    
    # We'll use registers:
    #   rsi = pointer to A[i]
    #   rdx = pointer to A[i+1]
    #   rcx = pointer to A[i-1]
    #   rdi = pointer to B[i]
    
    mov     %r8, %rax
    imul    %r11, %rax
    mov     %rax, %rcx
    add     %r12, %rcx        # A + i*n^2
    lea     (%r12,%rax,8), %rsi  # A + i*n^2*8
    
    lea     -1(%r8), %rax
    imul    %r11, %rax
    lea     (%r12,%rax,8), %rdi  # A + (i-1)*n^2*8
    
    lea     1(%r8), %rax
    imul    %r11, %rax
    lea     (%r12,%rax,8), %rdx  # A + (i+1)*n^2*8
    
    # B[i] pointer
    mov     %r8, %rax
    imul    %r11, %rax
    lea     (%r13,%rax,8), %rcx  # B + i*n^2*8
    
    # Loop over j
    xor     %r9, %r9          # j iterator (0..n-3)
.Lj_loop_B:
    cmp     %rbx, %r9
    jge     .Lnext_i_B
    
    # Compute j offsets for row i-1, i, i+1
    mov     %r9, %rax
    imul    %r15, %rax        # j*n
    # Need to multiply by 8 for byte offset later
    shl     $3, %rax          # j*n*8
    
    # Pointers for current row (j fixed)
    lea     (%rsi,%rax), %rsi_j   # A[i][j]
    lea     (%rdi,%rax), %rdi_j   # A[i-1][j]
    lea     (%rdx,%rax), %rdx_j   # A[i+1][j]
    lea     (%rcx,%rax), %rcx_j   # B[i][j]
    
    # Also need pointers for j-1 and j+1 rows
    lea     -8(%rax), %r11   # (j-1)*n*8
    lea     8(%rax), %r10    # (j+1)*n*8
    
    # Process k loop (0..n-3)
    xor     %rbp, %rbp        # k iterator
.Lk_loop_B:
    cmp     %rbx, %rbp
    jge     .Lnext_j_B
    
    # Load 4 doubles for the vectorized part
    mov     %rbp, %rax
    shl     $3, %rax          # k*8
    
    # Extract values: A[i][j][k], A[i-1][j][k], A[i+1][j][k], A[i][j-1][k], A[i][j+1][k], A[i][j][k+1], A[i][j][k-1]
    
    # But we can vectorize over k for a block of 4
    # Need to handle boundaries
    
    # For simplicity, let's do scalar code per k (for correctness)
    
    movups  (%rdi_j,%rax), %xmm0    # A[i-1][j][k..k+3]
    movups  (%rsi_j,%rax), %xmm1    # A[i][j][k..k+3]
    movups  (%rdx_j,%rax), %xmm2    # A[i+1][j][k..k+3]
    
    # Compute: 0.125*(A[i+1] - 2*A[i] + A[i-1])
    vsubpd  %xmm0, %xmm2, %xmm3    # A[i+1] - A[i-1]
    vaddpd  %xmm1, %xmm1, %xmm4    # 2*A[i]
    vsubpd  %xmm4, %xmm3, %xmm5    # A[i+1] - 2*A[i] + A[i-1]
    vmulpd  %xmm15, %xmm5, %xmm5   # 0.125 * ...
    
    # Now handle j-1 and j+1
    lea     (%rsi_j,%r10), %rax_j   # A[i][j+1]
    lea     (%rsi_j,%r11), %rdx_j   # A[i][j-1]
    # But need j+1 offset in n elements: (j+1)*n*8 = %r10
    # Actually careful: we have rsi_j already offset by j*n*8, so:
    
    # For j+1: rsi_j + n*8 = rsi_j + (n*8)
    lea     (%rsi_j,%r15,8), %rax_jp  # A[i][j+1] base
    lea     -8(%rsi_j), %rdx_jm     # A[i][j-1] base (since j-1 offset is -8* n, but we already added j*n*8, so -8*n)
    # Wait, j-1 * n*8 = (j-1)*n*8 = j*n*8 - n*8, so offset is -n*8 from rsi_j.
    lea     (%rsi_j), %rax_tmp
    sub     %r15, %rdx_jm_offset? 
    
    # Let's just recompute properly:
    mov     %r9, %rax
    sub     $1, %rax
    imul    %r15, %rax
    shl     $3, %rax          # (j-1)*n*8
    lea     (%rsi,%rax), %rdx_jm   # A[i][j-1]
    
    mov     %r9, %rax
    add     $1, %rax
    imul    %r15, %rax
    shl     $3, %rax          # (j+1)*n*8
    lea     (%rsi,%rax), %rax_jp   # A[i][j+1]
    
    # Now we have:
    #   rdx_jm = A[i][j-1]
    #   rax_jp = A[i][j+1]
    
    movups  (%rdx_jm,%rbp,8), %xmm6   # A[i][j-1][k..k+3]
    movups  (%rax_jp,%rbp,8), %xmm7   # A[i][j+1][k..k+3]
    
    vaddpd  %xmm6, %xmm7, %xmm0     # A[i][j-1] + A[i][j+1]
    vsubpd  %xmm4, %xmm0, %xmm0     # A[i][j-1] + A[i][j+1] - 2*A[i]
    vmulpd  %xmm15, %xmm0, %xmm0    # 0.125 * ...
    
    # Now k-1 and k+1 for the third term
    # We need A[i][j][k+1] and A[i][j][k-1], which are just next/prev doubles in the same row.
    # But we have vector of k..k+3, so need to handle by shifting.
    # For vectorized approach, we'd need special handling, but let's do scalar here.
    
    # Let's fallback: do scalar loop entirely for correctness.
    # For this example, we'll do scalar.
    
    # Actually let's just do scalar code (simple but correct)
    
    # Reset and do scalar loop
    jmp     .Lscalar_B
    
.Lnext_j_B:
    inc     %r9
    jmp     .Lj_loop_B
    
.Lnext_i_B:
    inc     %r8
    jmp     .Li_loop_B

.Lstep2_start:
    # Step 2: A from B (swap roles)
    xor     %r8, %r8
.Li_loop_A:
    cmp     %rbx, %r8
    jge     .Lnext_tstep
    
    # pointers for i-1,i,i+1 for B
    mov     %r8, %rax
    imul    %r11, %rax
    lea     (%r13,%rax,8), %rsi  # B[i]
    
    lea     -1(%r8), %rax
    imul    %r11, %rax
    lea     (%r13,%rax,8), %rdi  # B[i-1]
    
    lea     1(%r8), %rax
    imul    %r11, %rax
    lea     (%r13,%rax,8), %rdx  # B[i+1]
    
    # A[i] pointer
    mov     %r8, %rax
    imul    %r11, %rax
    lea     (%r12,%rax,8), %rcx  # A[i]
    
    xor     %r9, %r9          # j
.Lj_loop_A:
    cmp     %rbx, %r9
    jge     .Lnext_i_A
    
    # Similar to B loop but swap A and B
    
    # We'll just duplicate the scalar loop logic for now.
    # For brevity, I'll write a macro-like block.

    # scalar loop for this j
    # ... (same structure as before but with A and B swapped)
    
    # We'll write a scalar version here
    jmp     .Lscalar_A

.Lnext_i_A:
    inc     %r8
    jmp     .Li_loop_A

.Lnext_tstep:
    inc     %r10
    jmp     .Ltstep_loop

.Lscalar_B:
    # Scalar loop for step 1 (B from A)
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
    movsd   (%rax_jp,%rax), %xmm5  # A[i][j+1][k]
    movsd   (%rdx_jm,%rax), %xmm6  # A[i][j-1][k]
    movsd   %xmm0, %xmm7
    addsd   %xmm0, %xmm7          # 2*A[i]
    movsd   %xmm5, %xmm8
    subsd   %xmm7, %xmm8          # A[i][j+1] - 2*A[i]
    addsd   %xmm6, %xmm8          # + A[i][j-1]
    mulsd   %xmm15, %xmm8         # *0.125
    
    # term3 = 0.125*(A[i][j][k+1] - 2*A[i][j][k] + A[i][j][k-1])
    lea     8(%rax), %rbx_tmp
    movsd   (%rsi_j,%rbx_tmp), %xmm9   # A[i][j][k+1]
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
    jl      .Lscalar_B
    jmp     .Lnext_j_B_after_scalar

.Lnext_j_B_after_scalar:
    # need to correctly branch back
    jmp     .Lnext_j_B

.Lscalar_A:
    # Scalar loop for step 2 (A from B) - similar structure but A and B swapped
    # We'll implement similarly, but using B for reads and A for writes
    mov     %rbp, %rax
    shl     $3, %rax          # k*8
    movsd   (%rsi,%rax), %xmm0    # B[i][j][k]
    movsd   (%rdi,%rax), %xmm1    # B[i-1][j][k]
    movsd   (%rdx,%rax), %xmm2    # B[i+1][j][k]
    
    movsd   %xmm0, %xmm3
    addsd   %xmm0, %xmm3
    movsd   %xmm2, %xmm4
    subsd   %xmm3, %xmm4
    addsd   %xmm1, %xmm4
    mulsd   %xmm15, %xmm4
    
    # j+1 and j-1 for B
    mov     %r9, %rax
    add     $1, %rax
    imul    %r15, %rax
    shl     $3, %rax
    lea     (%rsi,%rax), %rax_jp   # B[i][j+1]
    mov     %r9, %rax
    sub     $1, %rax
    imul    %r15, %rax
    shl     $3, %rax
    lea     (%rsi,%rax), %rdx_jm   # B[i][j-1]
    
    mov     %rbp, %rax
    shl     $3, %rax
    movsd   (%rax_jp,%rax), %xmm5  # B[i][j+1][k]
    movsd   (%rdx_jm,%rax), %xmm6  # B[i][j-1][k]
    movsd   %xmm0, %xmm7
    addsd   %xmm0, %xmm7
    movsd   %xmm5, %xmm8
    subsd   %xmm7, %xmm8
    addsd   %xmm6, %xmm8
    mulsd   %xmm15, %xmm8
    
    lea     8(%rax), %rbx_tmp
    movsd   (%rsi,%rbx_tmp), %xmm9   # B[i][j][k+1]
    lea     -8(%rax), %rax_tmp2
    movsd   (%rsi,%rax_tmp2), %xmm10  # B[i][j][k-1]
    movsd   %xmm0, %xmm11
    addsd   %xmm0, %xmm11
    movsd   %xmm9, %xmm12
    subsd   %xmm11, %xmm12
    addsd   %xmm10, %xmm12
    mulsd   %xmm15, %xmm12
    
    addsd   %xmm4, %xmm0
    addsd   %xmm8, %xmm0
    addsd   %xmm12, %xmm0
    movsd   %xmm0, (%rcx,%rax)  # store to A[i][j][k]
    
    inc     %rbp
    cmp     %rbx, %rbp
    jl      .Lscalar_A
    jmp     .Lnext_j_A_after_scalar

.Lnext_j_A_after_scalar:
    jmp     .Lnext_j_A

.Ldone:
    add     $56, %rsp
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
