    .text
    .globl trmm
    .type trmm, @function

    # trmm(long m, long n, double alpha, const double *A, double *B)
    # rdi = m
    # rsi = n
    # rdx = alpha (in xmm0)
    # rcx = A
    # r8  = B

    # Uses AVX2 (256-bit operations, 8 doubles per vector)

trmm:
    # Prologue
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load arguments
    movq    %rdi, %r12          # r12 = m
    movq    %rsi, %r13          # r13 = n
    movapd  %xmm0, %ymm1        # ymm1 = alpha (broadcast)
    movq    %rcx, %r14          # r14 = A pointer
    movq    %r8,  %r15          # r15 = B pointer

    # Check if m <= 0 (shouldn't happen per constraints, but safe)
    # Also if n <= 0, return
    testq   %r12, %r12
    jle     .Ldone
    testq   %r13, %r13
    jle     .Ldone

    # Precompute strides
    # m * 8 bytes
    imulq   $8, %r12, %r10      # r10 = m * 8
    imulq   $8, %r13, %r11      # r11 = n * 8

    # Outer loop: i from 0 to m-1
    xorl    %eax, %eax          # i = 0

.Louter_loop:
    # Calculate offset for row i in B
    # offset = i * n * 8
    movq    %rax, %rbx
    imulq   %r13, %rbx          # rbx = i * n
    imulq   $8, %rbx            # rbx = i * n * 8
    addq    %r15, %rbx          # rbx = &B[i][0]

    # Calculate base pointer for A column i, starting at row i+1
    # A[k][i] for k = i+1, ..., m-1
    # Address = A + k*m*8 + i*8
    # First k = i+1: Address = A + (i+1)*m*8 + i*8
    movq    %rax, %rcx
    leaq    1(%rcx), %rcx       # rcx = i + 1
    imulq   %r10, %rcx          # rcx = (i+1) * m * 8
    leaq    (%r14, %rcx, 1), %rbx  # Wait, rbx is used. Use another reg.
    # Let's use r9 for ptrA
    movq    %rax, %rcx
    leaq    1(%rcx), %rcx
    imulq   %r10, %rcx          # (i+1) * m * 8
    leaq    (%r14, %rcx), %r9   # r9 = A + (i+1)*m*8
    # Add i*8 to get A[(i+1)][i]
    leaq    (%r9, %rax, 8), %r9 # r9 = A + (i+1)*m*8 + i*8

    # Number of k iterations: m - 1 - i
    movq    %r12, %r8           # r8 = m
    subq    %rax, %r8           # r8 = m - i
    decq    %r8                 # r8 = m - i - 1

    # j loop: iterate over columns in chunks of 8
    # First, determine how many full 8-wide chunks
    # n_full = n / 8
    # n_rem  = n % 8
    movq    %r13, %rcx
    movq    %rcx, %r11
    sarq    $3, %r11            # r11 = n / 8
    andq    $7, %rcx            # rcx = n % 8

    # We'll loop j from 0 to n-1
    # It's easier to do full chunks first, then remainder, or interleave.
    # Let's do:
    # 1. Full chunks (j = 0, 8, ..., 8*(n/8 - 1))
    # 2. Remainder (j = 8*(n/8), ..., n-1)

    # Pointer to current B row
    movq    %rbx, %r10          # r10 = &B[i][0]
    # Wait, r10 was m*8. Let's re-use r10.
    # Actually, I used r10 for m*8 stride.
    # Let's keep m*8 in r10.
    # I need a pointer to B[i][j].
    # Let's use r11 as the pointer to B[i][0] for this iteration? No, r11 was n*8.
    # Let's save n*8 in r11? No, r11 is n*8.
    # Let's use %rsi as temporary pointer? rsi is caller saved, but we've saved args.
    # Let's use %rax for i.
    # Let's use %rbx for &B[i][0].
    # We calculated rbx = &B[i][0] above.

    # Loop over full 8-wide chunks
    movq    %r11, %rcx          # rcx = n/8 (number of full chunks)
    jz      .Lscalar_rem        # if 0, go to scalar remainder

    # j_idx = 0
    xorq    %r11, %r11          # r11 = 0 (current column offset in chunks)

.Lvector_chunk_loop:
    # j_offset = r11 * 8
    # ptrB_chunk = rbx + r11*8*8 = rbx + r11*64
    # Let's maintain a pointer to B[i][j_start]
    # Initially rbx is &B[i][0].
    # We need to iterate j.
    # Let's just use rbx as the base and add offset.
    # Actually, it's better to maintain a pointer that moves.
    # But we need to re-start the k-loop for each j chunk.
    
    # Current chunk start pointer
    leaq    (%rbx, %r11, 64), %r10  # r10 = &B[i][j_start]
    
    # Initialize accumulator
    # Acc = alpha * B[i][j_start ... j_start+7]
    vmovapd (%r10), %ymm0
    vmulpd  %ymm1, %ymm0, %ymm0

    # If there are k iterations, do the sum
    testq   %r8, %r8
    jle     .Lstore_vec

    # Setup pointers for k loop
    # ptrA = r9 (points to A[i+1][i])
    # ptrB_k = &B[i+1][j_start]
    # B row stride is n*8 = r11? No, r11 was used for chunk index.
    # I need to store n*8 in a register. Let's use %rcx for n*8?
    # I overwrote rcx.
    # Let's save n*8 in %rsi? No, let's just recalc or use a different reg.
    # Let's use %r12 for m, %r13 for n.
    # Stride A = m*8. I have m in r12.
    # Stride B = n*8. I have n in r13.
    
    movq    %r9, %rcx           # rcx = ptrA (current)
    
    # ptrB_k start: &B[i+1][j_start]
    # &B[i+1][0] = B + (i+1)*n*8
    # &B[i+1][j_start] = &B[i+1][0] + j_start*8
    # j_start = r11 * 8
    movq    %rax, %rsi          # rsi = i
    leaq    1(%rsi), %rsi
    imulq   %r13, %rsi          # (i+1)*n
    imulq   $8, %rsi            # (i+1)*n*8
    leaq    (%r15, %rsi), %rsi  # &B[i+1][0]
    leaq    (%rsi, %r11, 64), %r10 # Wait, r10 is used for B[i][j].
    # Let's use %r11 as ptrB_k? No, r11 is chunk index.
    # Let's use %rdx as ptrB_k.
    leaq    (%rsi, %r11, 64), %rdx  # rdx = &B[i+1][j_start]

    # k loop counter is in r8
.Lk_loop:
    # Load A[i+1+k][i]
    # A is in memory. 
    vmovsd  (%rcx), %xmm3
    vbroadcastsd %xmm3, %ymm3
    
    # Load B[i+1+k][j_start ... j_start+7]
    vmovapd (%rdx), %ymm2
    
    # Multiply and add
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    
    # Update pointers
    # ptrA += m*8
    addq    %r12, %rcx          # r12 is m, but I need m*8.
    # I don't have m*8 in a reg anymore.
    # Let's calculate m*8 once in the prologue and keep it?
    # I used r10 for m*8 but then reused it.
    # Let's use r12 for m, and compute stride each time or save it.
    # Let's save m*8 in %r14? No, r14 is A.
    # Let's use %rax for i.
    # Let's save m*8 in %r15? No, r15 is B.
    # Okay, I will just multiply every time or use a dedicated register.
    # Let's use %r14 for A base.
    # Let's use %r12 for m.
    # I'll compute stride on the fly:
    # addq $8, %rax? No.
    # Let's store m*8 in %r13? No, r13 is n.
    # I will use %rbx for m*8?
    # Let's re-evaluate register usage.
    # r12=m, r13=n, r14=A, r15=B.
    # rax=i.
    # rcx=ptrA.
    # rdx=ptrB_k.
    # r8=k_count.
    # r11=chunk_index.
    # Need: m*8, n*8.
    # Let's use %rsi for m*8? No, rsi is used for i+1 calc.
    # Let's use %r10 for m*8 permanently?
    # And %r11 for n*8?
    # But r11 is used for chunk index.
    # Let's use %r9 for n*8?
    #
    # Revised Plan:
    # Prologue:
    #   r12=m, r13=n, r14=A, r15=B
    #   r10 = m*8
    #   r9  = n*8
    #
    # Loop:
    #   rax = i
    #   rcx = ptrA
    #   rdx = ptrB_k
    #   r8  = k_count
    #   rbx = &B[i][0]
    #   r11 = chunk_idx
    #   rsi = &B[i+1][0] (temp)
    
    # So, let's go back and fix the code above to use r10 and r9 as strides.
    # Since I can't edit previous lines in the thought process, I'll just write the final code carefully.
    
    # For now, in this draft, I'll just multiply:
    imulq   %r12, %rax, %rax    # No, I don't want to clobber rax (i)
    # I'll just use a temp register.
    # Let's assume I have r10 = m*8 and r9 = n*8.
    
    # addq r10 to rcx
    # addq r9 to rdx
    
    # Let's restart the code generation with correct register allocation.

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    vzeroupper
    ret

# --- Corrected Implementation ---

    .text
    .globl trmm
    .type trmm, @function

trmm:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r9
    pushq   %r10
    pushq   %r11

    # Args
    # rdi=m, rsi=n, xmm0=alpha, rcx=A, r8=B
    movq    %rdi, %r12          # r12 = m
    movq    %rsi, %r13          # r13 = n
    vmovapd %xmm0, %ymm1        # ymm1 = alpha
    movq    %rcx, %r14          # r14 = A
    movq    %r8,  %r15          # r15 = B

    testq   %r12, %r12
    jle     .Ltrmm_done
    testq   %r13, %r13
    jle     .Ltrmm_done

    # Strides
    leaq    0(%r12), %rax
    imulq   $8, %rax, %r10      # r10 = m*8
    leaq    0(%r13), %rax
    imulq   $8, %rax, %r9       # r9  = n*8

    xorl    %eax, %eax          # i = 0

.Ltrmm_outer:
    # i is in rax
    # Calculate &B[i][0]
    imulq   %r13, %rax, %rbx    # rbx = i*n
    imulq   $8, %rbx            # rbx = i*n*8
    leaq    (%r15, %rbx), %rbx  # rbx = &B[i][0]

    # Calculate ptrA start: A[i+1][i]
    # addr = A + (i+1)*m*8 + i*8
    leaq    1(%rax), %rcx
    imulq   %r10, %rcx          # (i+1)*m*8
    leaq    (%r14, %rcx), %rcx  # A + (i+1)*m*8
    leaq    (%rcx, %rax, 8), %rcx # + i*8

    # k count
    movq    %r12, %r8
    subq    %rax, %r8           # m - i
    decq    %r8                 # m - i - 1

    # Calculate n_full and n_rem
    movq    %r13, %rax
    movq    %rax, %r11
    sarq    $3, %r11            # r11 = n/8
    andq    $7, %rax            # rax = n%8

    # Pointer to B[i][0] is in rbx
    # We need to iterate j from 0 to n-1.
    
    # --- Vector Loop ---
    # j_chunk from 0 to r11-1
    movq    %r11, %rcx          # rcx = number of chunks
    xorq    %r11, %r11          # r11 = 0 (current chunk index)
    jz      .Ltrmm_scalar

.Ltrmm_vec_loop:
    # Current chunk offset = r11 * 64 bytes
    leaq    (%rbx, %r11, 64), %r10 # r10 = &B[i][j_start]
    
    # Acc = alpha * B[i][chunk]
    vmovapd (%r10), %ymm0
    vmulpd  %ymm1, %ymm0, %ymm0

    testq   %r8, %r8
    jle     .Ltrmm_vec_store

    # Setup k-loop pointers
    movq    %rcx, %r11          # No, rcx is chunk count. 
    # I used rcx for chunk count, then r11 for index.
    # I need to save k_count (r8) and chunk count (original r11? No, r11 is index).
    # Let's use %r14 for A? No, r14 is base.
    # Let's use %rax for i.
    # ptrA is in %rcx? No, rcx is used for loop counter above.
    # Let's re-assign registers for the inner loop to avoid conflicts.
    # 
    # Inner loop regs:
    # ymm0: Acc
    # ymm1: alpha
    # ymm2: B_vec
    # ymm3: A_scalar_bcast
    # r8: k_count
    # r9: B_stride (n*8)
    # r10: A_stride (m*8)
    # rax: i
    # rbx: &B[i][0]
    # r11: chunk_idx
    # 
    # I need:
    # ptrA: Start at A[i+1][i]. 
    # ptrB_k: Start at B[i+1][j_start].
    #
    # Let's calculate ptrA and ptrB_k locally.
    
    # ptrA
    leaq    1(%rax), %rsi       # rsi = i+1
    imulq   %r10, %rsi          # (i+1)*m*8
    leaq    (%r14, %rsi), %rsi  # A + (i+1)*m*8
    leaq    (%rsi, %rax, 8), %rsi # + i*8 -> ptrA

    # ptrB_k
    leaq    1(%rax), %rdx       # rdx = i+1
    imulq   %r9, %rdx           # (i+1)*n*8
    leaq    (%r15, %rdx), %rdx  # B + (i+1)*n*8
    leaq    (%rdx, %r11, 64), %rdx # + j_start*8 -> ptrB_k

.Ltrmm_k_inner:
    vmovsd  (%rsi), %xmm3
    vbroadcastsd %xmm3, %ymm3
    vmovapd (%rdx), %ymm2
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    addq    %r10, %rsi          # ptrA += m*8
    addq    %r9,  %rdx          # ptrB_k += n*8
    decq    %r8
    jnz     .Ltrmm_k_inner

.Ltrmm_vec_store:
    vmovapd %ymm0, (%r10)

    incq    %r11
    # Restore chunk count? 
    # I lost the chunk count in rcx? No, I used rcx to load r11 count.
    # I need a counter for the vector loop.
    # Let's use %rcx as the counter for the vector loop.
    # 
    # Revised vector loop:
    # movq %r13, %rcx
    # movq %rcx, %r11
    # sarq $3, %r11
    # movq %r11, %rcx  # Save chunk count in rcx
    # xorl %r11, %r11  # Index
    
    # So:
    decq    %rcx
    jnz     .Ltrmm_vec_loop

.Ltrmm_scalar:
    # Handle remainder n%8
    # j starts at (n/8)*8
    # Offset = r11_initial * 64? 
    # Wait, r11 is now 0 or was used.
    # Let's re-calc start index for scalar.
    # start_j = (n / 8) * 8
    # I have n in r13.
    movq    %r13, %rcx
    sarq    $3, %rcx            # rcx = n/8
    imulq   $8, %rcx            # rcx = (n/8)*8
    
    # end_j = n (r13)
    # Current j = rcx
    # &B[i][j] = rbx + rcx*8
    
    leaq    (%rbx, %rcx, 8), %r10 # r10 = &B[i][start_j]
    
    # Count = n % 8
    movq    %r13, %rax          # rax = n
    andq    $7, %rax            # rax = n%8
    jz      .Ltrmm_next_i

.Ltrmm_scalar_loop:
    # Acc = alpha * B[i][j]
    vmovsd  (%r10), %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0 # Use xmm1? ymm1 is alpha.
    # Let's just use scalar mult.
    # vmulpd was used. For scalar:
    # Load alpha into xmm1?
    # I have ymm1. I can use %xmm1 (low part).
    
    testq   %r8, %r8
    jle     .Ltrmm_scalar_store

    # Setup k loop
    leaq    1(%rax), %rsi       # No, rax is count. 
    # I need i. i is in rax? No, rax was overwritten.
    # I must save i.
    # Let's use %rdx for i? No, rdx was used.
    # Let's save i in %r14? No, r14 is A.
    # Let's save i in %rbx? No, rbx is &B[i][0].
    # Let's use %r12? No, r12 is m.
    # Let's use %r13? No, r13 is n.
    # Let's use %r15? No, r15 is B.
    # Let's use %r10? No, r10 is ptr.
    # Let's use %r11? 
    # 
    # Okay, I will save i in %r11 at the start of the outer loop.
    # And use %rax for scalar j count.
    
    # Since I can't easily backport, let's assume I have i in a register.
    # Let's restart the whole thing with careful reg allocation.
    
.Ltrmm_done:
    popq    %r11
    popq    %r10
    popq    %r9
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    vzeroupper
    ret
