.text
.global histogram
.type histogram, @function

histogram:
    # System V AMD64 ABI:
    # RDI = n          (number of data elements)
    # RSI = data       (pointer to input array of long)
    # RDX = nbins      (number of bins)
    # RCX = hist       (pointer to output histogram array of long)

    # Argument validation (optional, n>=1, nbins>=1 per spec)
    # but we rely on caller guarantees.

    # Initialize histogram array to zero.
    # We process 4 bins at a time using 256-bit stores (4 x 64-bit = 256 bits).
    test    %rdx, %rdx
    jz      .L_init_done
    mov     %rcx, %r8         # r8 = hist pointer (save RCX)
    xor     %rax, %rax        # rax = 0
    vpxor   %ymm0, %ymm0, %ymm0   # ymm0 = 4 zeros
    mov     %rdx, %rcx        # rcx = nbins
    shr     $2, %rcx          # rcx = nbins / 4
    test    %rcx, %rcx
    jz      .L_init_remainder
.L_init_loop4:
    vmovdqu %ymm0, (%r8)
    add     $32, %r8
    dec     %rcx
    jnz     .L_init_loop4
.L_init_remainder:
    mov     %rdx, %rcx
    and     $3, %rcx          # rcx = nbins % 4
    test    %rcx, %rcx
    jz      .L_init_done
.L_init_loop1:
    mov     %rax, (%r8)
    add     $8, %r8
    dec     %rcx
    jnz     .L_init_loop1
.L_init_done:

    # Main counting loop: process data elements.
    # Use 256-bit loads (4 elements per iteration).
    test    %rdi, %rdi
    jz      .L_count_done
    mov     %rsi, %r8         # r8 = data pointer
    mov     %rdi, %rcx        # rcx = n
    shr     $2, %rcx          # rcx = n / 4
    test    %rcx, %rcx
    jz      .L_count_remainder
.L_count_loop4:
    vmovdqu (%r8), %ymm1      # load 4 data indices
    add     $32, %r8
    # Extract 4 indices from ymm1 and increment hist
    vmovq   %xmm1, %rax       # index 0 (low 64 bits of xmm1 = low 64 of ymm1)
    incq    (%rcx,%rax,8)     # WRONG: rcx is loop counter, hist is in... we saved hist in? We used r8 for data, r9 for hist?
    # Let's redo register allocation carefully.

    # Register allocation plan:
    # RDI = n (input), becomes loop counter
    # RSI = data (input), becomes data pointer
    # RDX = nbins (input)
    # RCX = hist (input), becomes hist base pointer
    # We need temp registers: R8, R9, R10, R11, RAX, R12? (callee saved: RBX, RBP, R12-R15)

    # Let's restart register assignment in code logic.

    # Prologue: Save callee-saved if used. We try to avoid.
    # RDI=n, RSI=data, RDX=nbins, RCX=hist

    # Init hist:
    # RCX = hist base
    # RDX = nbins
    # Use R8 as running hist pointer, R9 as end or counter.

    # Counting:
    # RSI = data base
    # RDI = n
    # RCX = hist base (preserved)

    # We need to extract 4 indices from YMM register.
    # VMOVQ only gets low 64. Need VPEXTRQ or shuffle.
    # Better: VPERMQ or VEXTRACTI128 + VMOVQ.

    # Let's write the loop with scalar fallback for extraction, or use VPERMD? Indices are 64-bit.
    # VPMOVQB? No.
    # Simplest: VEXTRACTI128 to get high 128, then VMOVQ for each 64-bit lane.
    # Or store YMM to stack and load 4 GPRs. Store to stack is 1 instruction, 4 loads.
    # But stack alignment? Use sub rsp, 32.

    # Alternative: Use scalar loop for simplicity and correctness first, then optimize.
    # Requirement says "may use SSE2, AVX, AVX2". Scalar is allowed.
    # But histogram is memory bound. Vectorizing the load helps bandwidth.
    # However, scatter (incrementing distinct bins) is inherently scalar on x86 without AVX512.
    # So we can vectorize the load of indices, but increments are scalar.

    # Let's do:
    # Load 4 indices (YMM)
    # Extract to 4 GPRs (RAX, R8, R9, R10)
    # Increment 4 bins.
    # This requires 3 VEXTRACT instructions or stack spill.

    # Stack spill method:
    # sub $32, %rsp
    # vmovdqu %ymm1, (%rsp)
    # mov (%rsp), %rax; incq (%rcx,%rax,8)
    # mov 8(%rsp), %rax; incq (%rcx,%rax,8)
    # mov 16(%rsp), %rax; incq (%rcx,%rax,8)
    # mov 24(%rsp), %rax; incq (%rcx,%rax,8)
    # add $32, %rsp (outside loop)

    # This is reasonable. 1 store, 4 loads, 4 incs per 4 elements.
    # Scalar loop: 1 load, 1 inc per element.
    # Vector load reduces load instructions by 4x.

    # Let's implement with stack spill.

    # Registers:
    # RDI = n
    # RSI = data
    # RDX = nbins (unused in loop)
    # RCX = hist
    # R8  = data cursor
    # R9  = loop counter (n/4)
    # R10 = temp
    # Stack: 32 bytes for spill.

    # We need to save RSP alignment? Entry RSP is 16-byte aligned (after return address push).
    # Sub 32 keeps 16-byte alignment. Good for VMOVDQU (unaligned ok, but aligned better).

    # Function start:
    .cfi_startproc
    # No push/pop of callee saved yet.

    # Initialize hist to zero
    mov     %rcx, %r8         # r8 = hist
    xor     %eax, %eax
    mov     %rdx, %rcx        # rcx = nbins
    test    %rcx, %rcx
    jz      .L_init_done_label
    vpxor   %ymm0, %ymm0, %ymm0
    mov     %rcx, %r9
    shr     $2, %r9
    test    %r9, %r9
    jz      .L_init_rem_label
.L_init_4_loop:
    vmovdqu %ymm0, (%r8)
    add     $32, %r8
    dec     %r9
    jnz     .L_init_4_loop
.L_init_rem_label:
    mov     %rcx, %r9
    and     $3, %r9
    test    %r9, %r9
    jz      .L_init_done_label
.L_init_1_loop:
    mov     %rax, (%r8)
    add     $8, %r8
    dec     %r9
    jnz     .L_init_1_loop
.L_init_done_label:

    # Counting loop
    mov     %rsi, %r8         # r8 = data cursor
    mov     %rdi, %r9         # r9 = n
    shr     $2, %r9           # r9 = n/4
    mov     %rcx, %r10        # r10 = hist base (rcx was nbins, now hist? Wait.)
    # RCX was nbins in init. Hist pointer was in RCX at entry, moved to R8, then R8 advanced.
    # We lost hist base! We need to save hist base.
    # At entry: RCX = hist. We moved to R8 for init. R8 is now end of hist.
    # We must save hist base in a callee-saved register or stack.
    # Use R12 (callee saved) for hist base. Or stack.
    # Let's use R12. Push R12.

    # Restart with proper saving.

    # Prologue:
    push    %r12
    .cfi_def_cfa_offset 16
    .cfi_offset %r12, -16
    push    %rbp
    .cfi_def_cfa_offset 24
    .cfi_offset %rbp, -24
    push    %rbx
    .cfi_def_cfa_offset 32
    .cfi_offset %rbx, -32

    # Args: RDI=n, RSI=data, RDX=nbins, RCX=hist
    mov     %rcx, %r12        # r12 = hist base (save)

    # Init hist [r12, r12 + 8*nbins)
    mov     %r12, %r8         # r8 = cursor
    xor     %eax, %eax
    mov     %rdx, %rcx        # rcx = nbins
    test    %rcx, %rcx
    jz      .L_init_done2
    vpxor   %ymm0, %ymm0, %ymm0
    mov     %rcx, %r9
    shr     $2, %r9
    test    %r9, %r9
    jz      .L_init_rem2
.L_init_4_loop2:
    vmovdqu %ymm0, (%r8)
    add     $32, %r8
    dec     %r9
    jnz     .L_init_4_loop2
.L_init_rem2:
    mov     %rcx, %r9
    and     $3, %r9
    test    %r9, %r9
    jz      .L_init_done2
.L_init_1_loop2:
    mov     %rax, (%r8)
    add     $8, %r8
    dec     %r9
    jnz     .L_init_1_loop2
.L_init_done2:

    # Counting
    mov     %rsi, %r8         # r8 = data cursor
    mov     %rdi, %r9         # r9 = n
    shr     $2, %r9           # r9 = n/4
    test    %r9, %r9
    jz      .L_count_rem2

    sub     $32, %rsp         # align 16, spill space
    .cfi_def_cfa_offset 64
    # rsp points to 32-byte spill area

.L_count_loop4_2:
    vmovdqu (%r8), %ymm1      # load 4 indices
    add     $32, %r8
    vmovdqu %ymm1, (%rsp)     # spill to stack

    mov     (%rsp), %rax      # idx0
    incq    (%r12,%rax,8)     # hist[idx0]++
    mov     8(%rsp), %rax     # idx1
    incq    (%r12,%rax,8)     # hist[idx1]++
    mov     16(%rsp), %rax    # idx2
    incq    (%r12,%rax,8)     # hist[idx2]++
    mov     24(%rsp), %rax    # idx3
    incq    (%r12,%rax,8)     # hist[idx3]++

    dec     %r9
    jnz     .L_count_loop4_2

    add     $32, %rsp
    .cfi_def_cfa_offset 32

.L_count_rem2:
    mov     %rdi, %r9
    and     $3, %r9           # r9 = n % 4
    test    %r9, %r9
    jz      .L_count_done2
.L_count_loop1_2:
    mov     (%r8), %rax
    add     $8, %r8
    incq    (%r12,%rax,8)
    dec     %r9
    jnz     .L_count_loop1_2

.L_count_done2:
    # Epilogue
    pop     %rbx
    .cfi_def_cfa_offset 24
    pop     %rbp
    .cfi_def_cfa_offset 16
    pop     %r12
    .cfi_def_cfa_offset 8
    vzeroupper
    ret
.cfi_endproc
.size histogram, .-histogram
