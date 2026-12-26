# GNU assembler, AT&T syntax, x86-64 Linux
# void sort8(long n, long *a)
# Sort each group of 8 consecutive 64-bit integers in ascending order.
# Uses AVX2 (vinserti128, vpminsq, vpmaxsq, vpinsrq, vpmovzxbd, etc.)
# but we can also do it with just scalar or SSE2. Let's use AVX2 for efficiency.

.text
.globl sort8
.type sort8, @function

sort8:
    # System V ABI:
    #   rdi = n
    #   rsi = a (pointer to array)
    #
    # We process n/8 groups. Each group has 8 elements = 64 bytes.
    #
    # Strategy: For each group of 8, sort them using a sequence of
    # min/max operations. A bitonic sort network for 8 elements works well.
    #
    # Bitonic sort network for 8 elements (0-indexed):
    # Comparators (i, j, desc) means: compare a[i] and a[j], if desc then swap so that larger goes to position i, smaller to j.
    #
    # Standard 8-element bitonic sort:
    # Step 1: Sort pairs
    #   (0,1,1) (2,3,1) (4,5,1) (6,7,1)
    # Step 2: Sort quads
    #   (0,2,1) (1,3,1) (4,6,1) (5,7,1)
    #   (0,1,1) (2,3,1) (4,5,1) (6,7,1)
    # Wait, let me use the standard bitonic sort network for 8:
    #
    # Actually, the standard 8-element bitonic sort network has these comparators:
    # (0,1,1), (2,3,1), (4,5,1), (6,7,1)
    # (0,2,1), (1,3,1), (4,6,1), (5,7,1)
    # (0,4,1), (1,5,1), (2,6,1), (3,7,1)
    # (0,1,1), (2,3,1), (4,5,1), (6,7,1)
    # (0,2,1), (1,3,1), (4,6,1), (5,7,1)
    # (0,1,1), (2,3,1), (4,5,1), (6,7,1)
    #
    # Wait, I need to double-check. A bitonic sort for n=8:
    # 
    # The comparators in the standard 8-element bitonic sort network:
    # Round 1: (0,1,1), (2,3,1), (4,5,1), (6,7,1)
    # Round 2: (0,2,1), (1,3,1), (4,6,1), (5,7,1)
    # Round 3: (0,4,1), (1,5,1), (2,6,1), (3,7,1)
    # Round 4: (0,1,1), (2,3,1), (4,5,1), (6,7,1)
    # Round 5: (0,2,1), (1,3,1), (4,6,1), (5,7,1)
    # Round 6: (0,1,1), (2,3,1), (4,5,1), (6,7,1)
    #
    # That's 24 comparators. But wait, after round 3, the lower half (0-3) and upper half (4-7) are both bitonic sequences... let me just verify with a known implementation.
    #
    # Actually, I recall that the minimal bitonic sort network for 8 elements uses:
    # (0,4,1), (1,5,1), (2,6,1), (3,7,1)
    # (0,2,1), (1,3,1), (4,6,1), (5,7,1)
    # (0,1,1), (2,3,1), (4,5,1), (6,7,1)
    # 
    # Hmm, that's only 12 comparators. Let me think again.
    #
    # A bitonic sequence of length 8: first split into two halves of 4, then recursively sort each half, then merge.
    # 
    # For an unsorted input, we need to first make it bitonic. One way: sort first 4 ascending, sort last 4 descending, then the whole thing is bitonic, then merge.
    # 
    # Sorting 4 elements requires: (0,2), (1,3), (0,1), (2,3), (1,2) -- 5 comparators for ascending.
    # For descending: same network but with all directions reversed, or just swap the comparator directions.
    #
    # So:
    # Phase 1: Sort a[0..3] ascending, a[4..7] descending
    #   a[0..3] ascending: (0,2,1), (1,3,1), (0,1,1), (2,3,1), (1,2,1)
    #   a[4..7] descending: (4,6,0), (5,7,0), (4,5,0), (6,7,0), (5,6,0)
    #   where 1=ascending (smaller first), 0=descending (larger first)
    #
    # Phase 2: Merge the bitonic sequence (ascending 0-3, descending 4-7)
    #   (0,4,1), (1,5,1), (2,6,1), (3,7,1)
    #   (0,2,1), (1,3,1), (4,6,1), (5,7,1)
    #   (0,1,1), (2,3,1), (4,5,1), (6,7,1)
    #
    # Total: 10 + 12 = 22 comparators.
    #
    # Each comparator: min/max of two elements. In AVX2, we can do this with vector ops.
    # 
    # Let me implement this with scalar load/store and AVX2 min/max for pairs.
    # Actually, it's easier to load 8 elements into 2 YMM registers (4 each), do the ops, then store back.
    #
    # Let's use:
    #   ymm0: holds a[0..3] (4 x 64-bit)
    #   ymm1: holds a[4..7] (4 x 64-bit)
    #
    # For a comparator (i, j, dir) where i < 4 and j < 4 (within same ymm), we need element-wise compare.
    # For cross-ymm comparators, we need to extract/insert or use shuffles.
    #
    # This is getting complex. Let me just do it with scalar min/max operations, which is simpler and still efficient enough.
    #
    # Actually, let me use a hybrid: load 8 values into registers, do min/max with scalar instructions.
    #
    # Registers for the 8 elements:
    #   rax = a[0], rbx = a[1], rcx = a[2], rdx = a[3]
    #   r8  = a[4], r9 = a[5], r10 = a[6], r11 = a[7]
    #
    # But that's a lot of registers. Let me use memory loads and stores, and keep intermediate results in registers.
    #
    # Actually, let me just do it with a helper that sorts 8 elements. Since we can't call other functions, I'll inline it.
    #
    # Let me use a different approach: use SSE2/AVX to load 4 ints into a register, do min/max within, etc.
    #
    # Simpler approach: Just use 8 scalar registers and do the min/max network.
    #
    # Comparator (i, j, dir):
    #   if dir == ascending (1):
    #     tmp = min(val_i, val_j)
    #     val_i = tmp
    #     val_j = max(val_i_original, val_j_original) = max(old_val_i, old_val_j)
    #   if dir == descending (0):
    #     tmp = max(val_i, val_j)
    #     val_i = tmp
    #     val_j = min(old_val_i, old_val_j)
    #
    # I'll use cmov or conditional moves. Actually, for signed 64-bit, I can use:
    #   cmp rX, rY
    #   cmovl rX, rY  ; if ascending and rX < rY, swap... no wait.
    #
    # For ascending: if rX > rY, swap. So:
    #   cmp rX, rY
    #   cmovg tmp, rY   ; if rX > rY, tmp = rY
    #   cmovg rY, rX    ; if rX > rY, rY = rX  
    #   cmovle rX, tmp  ; if rX <= rY, rX = tmp (which is rX)
    # This is messy.
    #
    # Better: 
    #   mov tmp, rX
    #   cmp rX, rY
    #   cmovg rX, rY    ; if rX > rY, rX = rY (smaller goes to rX)
    #   cmovl rY, tmp   ; if rY > rX (i.e., tmp > rY), rY = tmp (larger goes to rY)
    #   ; This gives: rX = min(original rX, rY), rY = max(original rX, rY)
    #
    # For descending:
    #   mov tmp, rX
    #   cmp rX, rY
    #   cmovl rX, rY    ; if rX < rY, rX = rY (larger goes to rX)
    #   cmovg rY, tmp   ; if rY < rX (i.e., tmp > rY), rY = tmp (smaller goes to rY)
    #   ; This gives: rX = max(original rX, rY), rY = min(original rX, rY)
    
    # Let me assign registers:
    #   a[0] -> r12
    #   a[1] -> r13
    #   a[2] -> r14
    #   a[3] -> r15
    #   a[4] -> rbp
    #   a[5] -> rdi (but rdi is used for n... save it)
    #   a[6] -> rsi (but rsi is a pointer... save it)
    #   a[7] -> r8
    #
    # I need to save rdi and rsi, or use other registers.
    # Available GPRs: rax, rbx, rcx, rdx, r8, r9, r10, r11, r12, r13, r14, r15, rbp, rsp
    # I'll use: r12, r13, r14, r15, r8, r9, r10, r11 for the 8 elements.
    # rbp for loop pointer, rax for temp, rbx for temp, rcx for count.
    
    push rbp
    mov rbp, rsi        # rbp = a pointer
    mov rcx, rdi        # rcx = n
    # n/8 groups
    shr rcx, 3          # rcx = n/8
    
    .Lsort8_loop:
    # Load 8 elements
    mov r12, [rbp]      # a[0]
    mov r13, [rbp+8]    # a[1]
    mov r14, [rbp+16]   # a[2]
    mov r15, [rbp+24]   # a[3]
    mov r8,  [rbp+32]   # a[4]
    mov r9,  [rbp+40]   # a[5]
    mov r10, [rbp+48]   # a[6]
    mov r11, [rbp+56]   # a[7]
    
    # Phase 1: Sort first 4 ascending, last 4 descending
    # First 4 ascending:
    # (0,2,1): r12, r14
    mov rax, r12
    cmp r12, r14
    cmovg r12, r14
    cmovl r14, rax
    # (1,3,1): r13, r15
    mov rax, r13
    cmp r13, r15
    cmovg r13, r15
    cmovl r15, rax
    # (0,1,1): r12, r13
    mov rax, r12
    cmp r12, r13
    cmovg r12, r13
    cmovl r13, rax
    # (2,3,1): r14, r15
    mov rax, r14
    cmp r14, r15
    cmovg r14, r15
    cmovl r15, rax
    # (1,2,1): r13, r14
    mov rax, r13
    cmp r13, r14
    cmovg r13, r14
    cmovl r14, rax
    
    # Last 4 descending:
    # (4,6,0): r8, r10
    mov rax, r8
    cmp r8, r10
    cmovl r8, r10
    cmovg r10, rax
    # (5,7,0): r9, r11
    mov rax, r9
    cmp r9, r11
    cmovl r9, r11
    cmovg r11, rax
    # (4,5,0): r8, r9
    mov rax, r8
    cmp r8, r9
    cmovl r8, r9
    cmovg r9, rax
    # (6,7,0): r10, r11
    mov rax, r10
    cmp r10, r11
    cmovl r10, r11
    cmovg r11, rax
    # (5,6,0): r9, r10
    mov rax, r9
    cmp r9, r10
    cmovl r9, r10
    cmovg r10, rax
    
    # Now r12<=r13<=r14<=r15 and r8>=r9>=r10>=r11
    # The combined sequence is bitonic (ascending then descending).
    
    # Phase 2: Merge
    # (0,4,1): r12, r8
    mov rax, r12
    cmp r12, r8
    cmovg r12, r8
    cmovl r8, rax
    # (1,5,1): r13, r9
    mov rax, r13
    cmp r13, r9
    cmovg r13, r9
    cmovl r9, rax
    # (2,6,1): r14, r10
    mov rax, r14
    cmp r14, r10
    cmovg r14, r10
    cmovl r10, rax
    # (3,7,1): r15, r11
    mov rax, r15
    cmp r15, r11
    cmovg r15, r11
    cmovl r11, rax
    
    # (0,2,1): r12, r14
    mov rax, r12
    cmp r12, r14
    cmovg r12, r14
    cmovl r14, rax
    # (1,3,1): r13, r15
    mov rax, r13
    cmp r13, r15
    cmovg r13, r15
    cmovl r15, rax
    # (4,6,1): r8, r10
    mov rax, r8
    cmp r8, r10
    cmovg r8, r10
    cmovl r10, rax
    # (5,7,1): r9, r11
    mov rax, r9
    cmp r9, r11
    cmovg r9, r11
    cmovl r11, rax
    
    # (0,1,1): r12, r13
    mov rax, r12
    cmp r12, r13
    cmovg r12, r13
    cmovl r13, rax
    # (2,3,1): r14, r15
    mov rax, r14
    cmp r14, r15
    cmovg r14, r15
    cmovl r15, rax
    # (4,5,1): r8, r9
    mov rax, r8
    cmp r8, r9
    cmovg r8, r9
    cmovl r9, rax
    # (6,7,1): r10, r11
    mov rax, r10
    cmp r10, r11
    cmovg r10, r11
    cmovl r11, rax
    
    # Store back
    mov [rbp], r12
    mov [rbp+8], r13
    mov [rbp+16], r14
    mov [rbp+24], r15
    mov [rbp+32], r8
    mov [rbp+40], r9
    mov [rbp+48], r10
    mov [rbp+56], r11
    
    # Next group
    add rbp, 64
    dec rcx
    jnz .Lsort8_loop
    
    pop rbp
    ret

.size sort8, .-sort8
