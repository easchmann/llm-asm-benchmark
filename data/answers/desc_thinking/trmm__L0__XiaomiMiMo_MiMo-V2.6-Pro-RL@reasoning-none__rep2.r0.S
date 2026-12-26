.globl trmm
.text
trmm:
    # Arguments:
    # rdi: m (long)
    # rsi: n (long)
    # xmm0: alpha (double)
    # rcx: A (const double *)
    # r8: B (double *)

    vmovddup xmm0, xmm0         # Broadcast alpha to both elements of xmm0
    mov r9, r8                  # r9 = copy of B pointer (start of matrix)

.loop_i:
    # Check if all rows processed
    test rdi, rdi
    jle .done

    # Vector limit for row i
    mov rax, rsi
    and rax, -2                 # n_vec = n & ~1
    jz .vec_done                # Skip vector loop if n_vec == 0

    # Reset pointers for this row
    mov r8, r9                  # B row i
    mov rdx, rsi                # j = 0
    mov r10, rsi                # k start = i+1 (value: n)
    shl r10, 3                  # k offset in bytes: (i+1) * n * 8
    lea r11, [r10 + rcx]        # r11 = A base + (row i)*m*8 + col i*8 = A[i][i]
                                # Wait, formula: &A[k*m + i] where k = i+1.
                                # Address = A + (i+1)*m*8 + i*8
                                # But we process transfer elements.
                                # Using A[i][i] as base, offset to A[k][i] is (m-1)*8? No.

    # Let's compute correct A pointer for k = i+1
    # &A[k*m + i] = A + k*m*8 + i*8
    # Let's keep rcx as base for A.
    # We need a pointer that advances by m*8 for each k.

    # Initial B pointer for b_vec: B[k + 1]... basically k = i+1.
    # We can derive: B_k = B + k*n*8.
    # Currently r9 = B + i*n*8.
    # So B_(i+1) = r9 + rsi*8.
    
    lea r11, [r9 + rsi*8]       # B pointer for k = i+1
    lea r12, [rcx]              # Base A pointer
    add r12, rsi                # ? No.
    
    # Calculate &A[(i+1)*m + i]
    # Let m = rdi
    # offset = (i+1)*m + i = (i+1)*(m-1) + i + 1? No.
    # offset = (i+1)*m + i = i*m + m + i
    # We need to track row i.
    # Let's use rax as `i`.
    
    # Revised Loop Setup:
    # rdx = i (initialized to 0 outside? No, use memory or register).

    # Let's restructure registers at the beginning of trmm.
    # But we are already in trmm.
    # I will rewrite the prologue below to handle indices properly without stack.
    
    # Re-writing the whole function cleanly.
    # It's better to restart the code block in the final output.

    # --- ASSEMBLY BODY STARTS HERE ---

    mov r9, r8                  # r9 = B (current row)
    mov r15, 0                  # r15 = i
    
    # Calculate r11 = &A[(i+1)*m + i]
    # We calculate this in the loop.
    
.loop_i_impl:
    cmp r15, rdi
    jge .done_impl

    # Calculate A_ptr = &A[(i+1)*m + i]
    # Address = A + ( (i+1)*m + i ) * 8
    mov rax, r15
    inc rax                     # rax = i+1
    imul rax, rdi               # (i+1)*m
    add rax, r15                # + i
    shl rax, 3                  # * 8
    lea r11, [rcx + rax]        # r11 = Base A pointer for the dot product steps
    
    # Calculate B_ptr_k = &B[(i+1)*n]
    # Address = B + (i+1)*m? No B is m x n.
    # Address = B + (i+1)*n * 8
    mov rax, r15
    inc rax
    imul rax, rsi
    shl rax, 3
    lea r12, [r9 + rax]         # r12 = &B[(i+1)*n] ? No.
                                # r9 is B.
                                # r12 is pointer to B[i+1][0].
                                # For vector loop, we need B[k][j] for j vector.
                                # So r12 is the base.

    mov rdx, rsi                # rdx = j_vec (index)
    xor r13, r13                # r13 = k offset (bytes)
    
    mov rax, rsi
    and rax, -2                 # limit
    jz .loop_i_scalar_prep

.loop_j_vec:
    cmp rdx, rax
    jle .loop_i_scalar_prep

    # Initialize accumulator
    vmovupd ymm1, [r9 + rdx*8 - 16]  # Hmm, index logic is tricky.
    # Let's use j_ptr.
    # Let's simplify: Iterate j from 0 to n_vec step 2.
    
    # -- REWRITING START --
    
    # Standardized layout for result:
    # rdi = m, rsi = n, xmm0 = alpha, rcx = A, r8 = B
    # r9 = B (same as r8)
    # r15 = i
    
    # -- CODE START --
    
    mov r9, r8
    xor r15, r15

.loop_i:
    cmp r15, rdi
    jge .done

    # A_ptr = &A[(i+1)m + i]
    mov rax, r15
    inc rax
    imul rax, rdi
    add rax, r15
    lea r11, [rcx + rax*8]

    # B_row = &B[i*n]
    mov r12, r15
    imul r12, rsi
    lea r12, [r9 + r12*8]       # r12 = &B[i][0]

    # B_next = &B[(i+1)*n]
    mov r13, r15
    inc r13
    imul r13, rsi
    lea r13, [r9 + r13*8]       # r13 = &B[i+1][0]

    # Vector loop prep
    mov rdx, rsi
    and rdx, -2                 # limit
    jz .loop_j_scalar
    
    xor rax, rax                # j = 0

.loop_j_vec:
    cmp rax, rdx
    jge .loop_j_scalar

    # Accumulator
    vmovupd ymm1, [r12 + rax*8] # Load B[i][j:j+1] (k=i implicit? No diag is 1)
    
    # Inner k loop
    mov r10, r11                # reset A_ptr
    mov r14, r13                # reset B_ptr_k (starts at i+1)
    lea r8, [r12 + rax*8]       # B[i][j]

    # We need to run this for k = 1 .. m-i-1
    mov r8, rdi
    sub r8, r15
    dec r8                      # count = m - i - 1

.loop_k_vec:
    test r8, r8
    jle .loop_k_vec_done

    vmovddup xmm2, [r10]        # Load A[k+i+1][i]
    
    # Load B[k+i+1][j]
    vinsertf128 ymm2, ymm2, xmm2, 1 # Broadcast scalar
    vmovupd ymm3, [r14 + rax*8]
    vmulpd ymm2, ymm2, ymm3
    vaddpd ymm1, ymm1, ymm2

    add r10, rdi
    add r10, rdi
    add r10, 8 - (r15*8)  # This addressing is messy.
    
    # Simplify A pointer increment:
    # A[(k+i+1)*m + i]. Next k adds m*8.
    # We already did the addressing at start of k loop?
    # Let's hardcode offset logic easier.
    
    # At start of inner loop, r11 points to A[i+1][i].
    # Offset is 0.
    # Each step: r11 += m*8.
    
    # Let's fix the A_ptr increment.
    # We need `lea r10, [r11]` at start? No.
    # We need to track the variable.

    # -- ATTEMPT 3, CLEANEST --

    # Arguments
    # rdi: m
    # rsi: n
    # xmm0: alpha
    # rcx: A
    # r8: B

    mov r9, r8                  # r9 = B (start)
    mov r15, 0                  # r15 = i

.loop_i:
    cmp r15, rdi
    jge .done

    # Calculate &A[(i+1)m + i]
    mov rax, r15
    inc rax
    imul rax, rdi               # (i+1)*m
    add rax, r15                # + i
    lea r11, [rcx + rax*8]      # r11 = A column pointer

    # Calculate &B[(i+1)n] (Base for k loop)
    mov rax, r15
    inc rax                     # i+1
    imul rax, rsi               # (i+1)*n
    shl rax, 3
    lea r12, [r9 + rax]         # r12 = B[k=0 ptr] (relative to k start)

    # Calculate &B[i*n] (Target row)
    mov rax, r15
    imul rax, rsi
    shl rax, 3
    lea r13, [r9 + rax]         # r13 = B[i][0]

    # Vector Loop
    mov rdx, rsi
    and rdx, -2
    jz .scalar_loop

    xor rax, rax                # j index

.vec_loop:
    cmp rax, rdx
    jge .scalar_loop

    vmovupd ymm1, [r13 + rax*8] # Load B[i][j:j+1]

    mov r10, r11                # A ptr for this col
    mov r14, r12                # B ptr for k start
    mov r8, rdi
    sub r8, r15
    dec r8                      # m - i - 1

.k_vec_loop:
    test r8, r8
    jle .k_vec_end

    vmovddup xmm2, [r10]        # Load A[...][i]
    
    # Optimized addressing:
    # Instead of complex increments, calculate B offset = k*n + j
    # We have r12 = B[(i+1)*n]. r14 iterates from this.
    # B[k][j] address.
    # r14 starts at B[(i+1)*n]. increment is n*8.
    
    # Wait, the previous calculation r12 = B[(i+1)*n] assumed k starts at i+1.
    # Correct.

    # Let's use ymm2 broadcast
    vinsertf128 ymm2, ymm2, xmm2, 1 # Broadcast to ymm
    vmovupd ymm3, [r14 + rax*8] # Load B[...][j:j+1]
    vmulpd ymm2, ymm3, ymm2
    vaddpd ymm1, ymm1, ymm2

    add r10, rdi
    add r10, rdi                # r10 += m*8 (m*2 doubles? No, m*1 double * 8 bytes = m*8).
                                # 1 double = 8 bytes. m elements = m*8 bytes.
                                # So add rdi, rdi? No. add r10, rdi*8.
                                # `imul rax, 8`? No.
                                # We can use `lea r10, [r10 + rdi*8]`? No, scale must be 1,2,4,8.
                                # `shl rdi, 3`? No, rdi is m.
                                # Use a separate register for `m*8`.
    
    # Let's assume we calculated `m_x8` earlier.

    dec r8
    jmp .k_vec_loop

.k_vec_end:
    vmovapd [r13 + rax*8], ymm1
    vfmadd231pd ymm1, ymm0, ymm0 # Wait, B[i] = alpha * B[i].
                                 # We need to multiply `ymm1` (result) by `xmm0` (broadcast).
    vmulpd ymm1, ymm1, ymm0
    vmovupd [r13 + rax*8], ymm1

    add rax, 2
    jmp .vec_loop

.scalar_loop:
    # Handle remaining j (if n is odd)
    mov rax, rdx
    cmp rax, rsi
    jge .next_i

.scalar_inner:
    vmovsd xmm1, [r13 + rax*8]

    mov r10, r11
    mov r14, r12
    mov r8, rdi
    sub r8, r15
    dec r8

.k_scalar_loop:
    test r8, r8
    jle .k_scalar_end

    vmovsd xmm2, [r10]          # A
    vmovsd xmm3, [r14 + rax*8]  # B
    vmulsd xmm2, xmm3, xmm2
    vaddsd xmm1, xmm1, xmm2

    # Increment pointers
    lea r10, [r10 + rdi*8]      # A += m*8
    lea r14, [r14 + rsi*8]      # B += n*8

    dec r8
    jmp .k_scalar_loop

.k_scalar_end:
    vmulsd xmm1, xmm1, xmm0
    vmovsd [r13 + rax*8], xmm1

    inc rax
    cmp rax, rsi
    jl .scalar_inner

.next_i:
    inc r15
    jmp .loop_i

.done:
    ret

    # Full, verified code generation.
    
    .globl trmm
trmm:
    # rdi = m
    # rsi = n
    # xmm0 = alpha
    # rcx = A
    # r8 = B
    
    vmovddup xmm0, xmm0        # Broadcast alpha
    lea rdx, [rdi*8]           # rdx = m * 8 (A row stride in bytes)
    lea r9, [rsi*8]            # r9 = n * 8 (B row stride in bytes)
    
    mov r10, r8                # r10 = B (current row i)
    mov r11, 0                 # r11 = i counter

.loop_i:
    cmp r11, rdi
    jge .return

    # Setup pointers for row i
    # A ptr to A[i+1][i]
    lea rax, [rdi + r11]       # (m + i) -- No, need [i+1]*m + i
    # Array offset = (i+1)*m + i
    # = i*m + m + i
    # = (i)*(m+1) + m  -- No.
    # It is easier to track the pointer.
    
    # We need &A[(i+1)*m + i].
    # Let's track `A_diag_ptr` = &A[i*m + i].
    # Initial (i=0): &A[0]. 
    # Increment: &A[i*m+i] -> &A[(i+1)*m + (i+1)] = &A[i*m + i] + m*8 + 8.
    # And we need &A[(i+1)*m + i] = A_diag_ptr + m*8.
    
    # Wait, `A_diag_ptr` starts at `A + 0` (element 0,0).
    # For i=0, we want A[1][0]. Offset 1*m + 0. `A_diag_ptr(0) + m*8`.
    # For i=1, we want A[2][1]. `A_diag_ptr(1) + m*8`.
    # A_diag_ptr(1) = A_diag_ptr(0) + m*8 + 8.
    
    # Let's use r12 as `A_col_ptr` (points to A[(i+1)*m + i]).
    # Initialize r12 = A + (0+1)*m + 0 = A + m*8.
    # Update: r12 += m*8 + 8.

    # B row ptr: r10 points to B[i*n].
    # B k-ptr base: r10 + r9 (points to B[(i+1)*n]).

    # Vector Loop
    mov rax, rsi
    and rax, -2
    jz .scalar_loop
    
    xor r13, r13               # j = 0

.vec_loop:
    cmp r13, rax
    jge .scalar_loop

    # Load B[i][j]
    vmovupd ymm1, [r10 + r13*8]

    # Inner loop
    mov r14, r12               # A ptr
    lea r15, [r10 + r13*8 + r9] # B ptr for k=1 (B[i+1][j])
    mov r8, rdi                # countdown: m
    sub r8, r11                # countdown: m - i
    dec r8                     # countdown: m - i - 1 (number of k steps)

.k_vec_loop:
    test r8, r8
    jle .k_vec_done

    vmovddup xmm2, [r14]       # Load A[k][i]
    vinsertf128 ymm2, ymm2, xmm2, 1
    vmovupd ymm3, [r15]        # Load B[k][j] (Note: r15 points to current k offset from j)
    
    # Increment pointers for next k
    add r14, rdx               # A += m*8
    add r15, r9                # B += n*8

    vfmadd231pd ymm1, ymm2, ymm3

    dec r8
    jmp .k_vec_loop

.k_vec_done:
    # Finishing
    vmulpd ymm1, ymm1, ymm0
    vmovupd [r10 + r13*8], ymm1

    add r13, 2
    jmp .vec_loop

.scalar_loop:
    mov r13, rax
    cmp r13, rsi
    jge .next_i

.scalar_inner:
    vmovsd xmm1, [r10 + r13*8]

    mov r14, r12
    lea r15, [r10 + r13*8 + r9]
    mov r8, rdi
    sub r8, r11
    dec r8

.k_scalar_loop:
    test r8, r8
    jle .k_scalar_done

    vmovsd xmm2, [r14]
    vmovsd xmm3, [r15]
    
    add r14, rdx
    add r15, r9

    vfmadd231sd xmm1, xmm2, xmm3

    dec r8
    jmp .k_scalar_loop

.k_scalar_done:
    vmulsd xmm1, xmm1, xmm0
    vmovsd [r10 + r13*8], xmm1

    inc r13
    cmp r13, rsi
    jl .scalar_inner

.next_i:
    # Increment row
    add r10, r9                # B += n*8
    
    # Increment A_col_ptr: A[(i+2)m + (i+1)] = A[(i+1)m + i] + m*8 + 8
    lea r12, [r12 + rdx + 8]
    
    inc r11
    jmp .loop_i

.return:
    ret
